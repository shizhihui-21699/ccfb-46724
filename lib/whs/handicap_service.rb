# frozen_string_literal: true

module WHS
  class HandicapService
    def initialize(repository, pcc_calculator: PccCalculator.new,
                   index_calculator: IndexCalculator.new, clock: -> { Time.now })
      @repo = repository
      @pcc_calculator = pcc_calculator
      @index_calculator = index_calculator
      @clock = clock
    end

    # 会员上传一场逐洞成绩。
    # raw_holes: { hole_number(Integer) => 实际杆数(Integer) },洞号与发球台定义一致。
    # 返回保存后的 Scorecard(含封顶明细、球场差点、微分等留痕)。
    def upload_score(member_id:, tee_id:, played_on:, raw_holes:)
      member = @repo.find_member(member_id)
      tee = @repo.find_tee(tee_id)
      date = normalize_date(played_on)
      holes_input = validate_raw_holes(raw_holes, tee)

      # 1) 按本人当前指数算球场差点,再按难度序号把让杆分到每洞
      course_handicap = CourseHandicap.calculate(member.handicap_index, tee)
      strokes = StrokeAllocation.allocate(course_handicap, tee.holes)

      # 2) 逐洞净双柏忌封顶
      adjusted, ags = ScoreAdjuster.adjust(holes_input, strokes, tee.holes)

      # 3) 计算本场微分。上传时当日 PCC 尚未统计,按 0 处理;
      #    日终调用 recalculate_pcc 后会统一重算。
      differential = DifferentialCalculator.differential(ags, tee, 0)

      # 九洞配对依赖"此前已挂起的卡",必须在当前卡入仓储之前抓取,
      # 否则 pending 查询会把新卡自己查出来。
      pending_nine = tee.nine_hole? ? @repo.pending_nine_hole_card(member_id) : nil

      card = Scorecard.new(
        id: "sc_#{@repo.next_seq}",
        member_id: member_id,
        tee_id: tee_id,
        played_on: date,
        uploaded_at: @clock.call,
        raw_holes: holes_input,
        adjusted_holes: adjusted,
        course_handicap: course_handicap,
        strokes_by_hole: strokes,
        differential: differential,
        pcc: 0,
        paired_with_id: nil
      )
      @repo.save_scorecard(card)

      # 4) 进入指数口径:18 洞直接计一场;9 洞等待下一张九洞卡配对
      if card.nine_hole?
        pair_nine_hole_card(member, card, pending_nine)
      else
        create_handicap_score(member, [card.id], differential, date)
        recalculate_member(member, date)
      end

      card
    end

    # 规则 5.6:日终重算某球场某日的 PCC,并联动刷新所有受影响会员的微分与指数。
    # 返回该日 18 洞 PCC(整数 -1..3;样本不足返回 0)。
    def recalculate_pcc(course_id:, played_on:)
      date = normalize_date(played_on)
      cards = @repo.scorecards_for_course_day(course_id, date)
      eighteen = cards.reject(&:nine_hole?)

      entries = eighteen.map do |card|
        tee = @repo.find_tee(card.tee_id)
        {
          # 统计口径:不含 PCC 的未舍入原始微分;
          # 指数取比赛日之前的快照,不用当日上传后被改写的当前指数
          raw_differential: DifferentialCalculator.raw_differential(
            card.adjusted_gross_score, tee, 0
          ),
          handicap_index: @repo.index_before(card.member_id, date)
        }
      end
      pcc18 = @pcc_calculator.calculate(entries)

      # 回写每张卡的 PCC 与微分(九洞卡使用九洞 PCC = 18 洞 PCC 的一半)
      cards.each do |card|
        tee = @repo.find_tee(card.tee_id)
        pcc = card.nine_hole? ? Rational(pcc18, 2) : pcc18
        card.pcc = pcc
        card.differential = DifferentialCalculator.differential(
          card.adjusted_gross_score, tee, pcc
        )
        @repo.save_scorecard(card)
      end

      # 重建受影响会员的合成微分,并重算指数
      cards.map(&:member_id).uniq.each do |member_id|
        rebuild_handicap_scores(member_id)
        recalculate_member(@repo.find_member(member_id), date)
      end

      pcc18
    end

    private

    def pair_nine_hole_card(member, card, pending)
      if pending.nil?
        # 首张九洞卡:挂起等待,指数不变
        return
      end

      combined = NineHolePairer.combine(pending.differential, card.differential)
      pending.paired_with_id = card.id
      card.paired_with_id = pending.id
      @repo.save_scorecard(pending)
      @repo.save_scorecard(card)

      # 合成场日期取后一张卡(即当前卡)的比赛日期
      create_handicap_score(member, [pending.id, card.id], combined, card.played_on)
      recalculate_member(member, card.played_on)
    end

    def create_handicap_score(member, scorecard_ids, differential, played_on)
      @repo.save_handicap_score(
        HandicapScore.new(
          id: "hs_#{@repo.next_seq}",
          member_id: member.id,
          scorecard_ids: scorecard_ids,
          differential: differential,
          played_on: played_on,
          created_seq: @repo.next_seq
        )
      )
    end

    # PCC 变更后,按记分卡上的最新微分重建该会员全部有效微分
    # (单卡 18 洞直接取卡微分;两张九洞卡重新合成)。
    def rebuild_handicap_scores(member_id)
      @repo.handicap_scores_for(member_id).each do |hs|
        hs.differential =
          if hs.scorecard_ids.size == 1
            @repo.find_scorecard(hs.scorecard_ids.first).differential
          else
            NineHolePairer.combine(
              *hs.scorecard_ids.map { |id| @repo.find_scorecard(id).differential }
            )
          end
        @repo.save_handicap_score(hs)
      end
    end

    def recalculate_member(member, as_of)
      recent = @repo.recent_differentials(member.id, 20)
      raw = @index_calculator.raw_index(recent.map(&:differential))

      final =
        if raw.nil?
          nil
        else
          # 先写当日快照前查询 LHI:新会员无历史快照 => 首轮不触发帽
          low = @repo.low_index_on(member.id, as_of)
          @index_calculator.apply_cap(raw, low)
        end

      @repo.upsert_index_snapshot(member.id, as_of, final)
      member.handicap_index = final
      @repo.save_member(member)
    end

    def validate_raw_holes(raw_holes, tee)
      unless raw_holes.is_a?(Hash)
        raise ValidationError, '逐洞杆数必须为 Hash: { 洞号 => 杆数 }'
      end

      expected = tee.holes.map(&:number).sort
      given = raw_holes.keys.sort
      raise ValidationError, "洞号必须恰好为 #{expected}" unless given == expected

      raw_holes.each do |num, strokes|
        unless strokes.is_a?(Integer) && strokes >= 1
          raise ValidationError, "第 #{num} 洞杆数必须为正整数"
        end
      end

      raw_holes
    end

    def normalize_date(value)
      value.is_a?(Date) ? value : Date.parse(value.to_s)
    rescue ArgumentError
      raise ValidationError, "无法识别的日期: #{value.inspect}"
    end
  end
end
