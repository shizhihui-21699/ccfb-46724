# frozen_string_literal: true

RSpec.describe WHS::HandicapService do
  let(:repo) { WHS::MemoryRepository.new }
  let(:tee) { tee_18(course_rating: 71.5, slope_rating: 132) }
  let(:tee9) { tee_9(course_rating: 35.6, slope_rating: 120) }

  before do
    repo.save_tee(tee)
    repo.save_tee(tee9)
  end

  def enroll(member)
    repo.save_member(member)
  end

  describe '#upload_score(18 洞端到端)' do
    it '完成让杆分配、逐洞封顶、微分计算并留痕' do
      member = enroll(member(handicap_index: BigDecimal('18.4')))
      svc = service(repo)

      # CH = 18.4 × 132/113 + (71.5 − 72) = 21.0
      card = svc.upload_score(
        member_id: member.id, tee_id: tee.id,
        played_on: '2026-03-01', raw_holes: raw_holes(tee, 8)
      )

      expect(card.course_handicap).to eq 21
      # SI 1-3 拿 2 杆,SI 4-18 拿 1 杆
      expect(card.strokes_by_hole[1]).to eq 2
      expect(card.strokes_by_hole[18]).to eq 1
      # NDB:SI1-3 = 4+2+2 = 8(打 8 不封顶);其余 = 4+2+1 = 7
      expect(card.adjusted_holes[1]).to eq 8
      expect(card.adjusted_holes[4]).to eq 7
      # AGS = 3×8 + 15×7 = 129
      expect(card.adjusted_gross_score).to eq 129
      # 微分 = 113/132 × (129 − 71.5) = 49.22 → 49.2
      expect(card.differential).to eq BigDecimal('49.2')
      expect(card.pcc).to eq 0
    end

    it '前两张卡不足 3 场,会员仍无指数;第三张后出指数(最低场 − 2)' do
      member = enroll(member(handicap_index: nil))
      svc = service(repo)

      svc.upload_score(member_id: member.id, tee_id: tee.id,
                       played_on: '2026-03-01', raw_holes: raw_holes(tee, 6))
      expect(repo.find_member(member.id).handicap_index).to be_nil

      svc.upload_score(member_id: member.id, tee_id: tee.id,
                       played_on: '2026-03-02', raw_holes: raw_holes(tee, 6))
      expect(repo.find_member(member.id).handicap_index).to be_nil

      c3 = svc.upload_score(member_id: member.id, tee_id: tee.id,
                            played_on: '2026-03-03', raw_holes: raw_holes(tee, 6))
      member = repo.find_member(member.id)
      # CH=0 时每洞 NDB=6,全部不封顶,AGS=108
      # 微分 = 113/132 × (108 − 71.5) = 31.22 → 31.2;指数 = 31.2 − 2 = 29.2
      expect(c3.adjusted_gross_score).to eq 108
      expect(member.handicap_index).to eq BigDecimal('29.2')
    end

    it '拒绝洞号不匹配和非法杆数' do
      member = enroll(member(handicap_index: BigDecimal('10.0')))
      svc = service(repo)

      bad_holes = raw_holes(tee, 6).tap { |h| h.delete(18) }
      expect {
        svc.upload_score(member_id: member.id, tee_id: tee.id,
                         played_on: '2026-03-01', raw_holes: bad_holes)
      }.to raise_error(WHS::ValidationError, /洞号/)

      expect {
        svc.upload_score(member_id: member.id, tee_id: tee.id,
                         played_on: '2026-03-01',
                         raw_holes: raw_holes(tee, 6).merge(1 => 0))
      }.to raise_error(WHS::ValidationError, /正整数/)
    end

    it '引用不存在的会员或发球台时报 NotFound' do
      svc = service(repo)
      expect {
        svc.upload_score(member_id: 'ghost', tee_id: tee.id,
                         played_on: '2026-03-01', raw_holes: raw_holes(tee, 6))
      }.to raise_error(WHS::NotFoundError)
    end

    it '+差点会员得到负让杆,高 SI 洞的净双柏忌被压到 par 以下' do
      # 坡度 113、CR=par:负 HI 直接给出负球场差点
      t = tee_18(id: 'tee-plus', course_id: 'cplus',
                 course_rating: 72.0, slope_rating: 113)
      repo.save_tee(t)
      m = enroll(member(id: 'plus', handicap_index: BigDecimal('-2.0')))
      svc = service(repo)

      card = svc.upload_score(member_id: m.id, tee_id: t.id,
                              played_on: '2026-03-01', raw_holes: raw_holes(t, 7))
      # CH = -2:SI 18、17 各倒扣 1 杆
      expect(card.course_handicap).to eq(-2)
      expect(card.strokes_by_hole.values_at(18, 17)).to eq [-1, -1]
      expect(card.strokes_by_hole[1]).to eq 0
      # SI18 的 NDB = 4 + 2 − 1 = 5,打 7 被封到 5;普通洞 NDB=6
      expect(card.adjusted_holes[18]).to eq 5
      expect(card.adjusted_holes[1]).to eq 6
      expect(card.adjusted_gross_score).to eq(16 * 6 + 2 * 5)
    end
  end

  describe '九洞卡配对(规则 5.1)' do
    it '首张九洞卡挂起不产生指数变化,第二张到场后合成一场' do
      member = enroll(member(handicap_index: nil))
      svc = service(repo)

      first = svc.upload_score(
        member_id: member.id, tee_id: tee9.id,
        played_on: '2026-03-01', raw_holes: raw_holes(tee9, 5)
      )
      expect(first.paired_with_id).to be_nil
      expect(repo.find_member(member.id).handicap_index).to be_nil
      expect(repo.recent_differentials(member.id)).to be_empty

      second = svc.upload_score(
        member_id: member.id, tee_id: tee9.id,
        played_on: '2026-03-08', raw_holes: raw_holes(tee9, 5)
      )
      expect(first.paired_with_id).to eq second.id
      expect(second.paired_with_id).to eq first.id

      hs = repo.recent_differentials(member.id)
      expect(hs.size).to eq 1
      expect(hs.first.scorecard_ids).to match_array [first.id, second.id]
      # 合成场日期取后一张卡
      expect(hs.first.played_on).to eq Date.new(2026, 3, 8)
      # 单九洞:CH=0,每洞 NDB=6,打 5 不封顶,AGS=45
      # 微分 = 113/120 × (45 − 35.6) = 8.851... → 8.9;合成 = 8.9 + 8.9 = 17.8
      expect(first.differential).to eq BigDecimal('8.9')
      expect(hs.first.differential).to eq BigDecimal('17.8')
    end

    it '三张九洞卡:前两张配对,第三张继续挂起(FIFO)' do
      member = enroll(member(handicap_index: nil))
      svc = service(repo)
      ids = 3.times.map do |i|
        svc.upload_score(
          member_id: member.id, tee_id: tee9.id,
          played_on: "2026-03-0#{i + 1}", raw_holes: raw_holes(tee9, 5)
        ).id
      end

      expect(repo.recent_differentials(member.id).size).to eq 1
      third = repo.find_scorecard(ids[2])
      expect(third.paired_with_id).to be_nil
      expect(repo.pending_nine_hole_card(member.id).id).to eq ids[2]
    end
  end

  describe '#recalculate_pcc(规则 5.6)' do
    it '8 张有效卡触发 PCC 并联动刷新微分' do
      # 坡度 113、CR 72、par 72:HI 15.0 → CH 15,
      # 构造 AGS 恰好 90 的卡 ⇒ 原始微分 = 90 − 72 = 18,与 HI 差 +3(中位)→ PCC +3
      t = tee_18(id: 'tee-pcc', course_id: 'cpcc',
                 course_rating: 72.0, slope_rating: 113)
      repo.save_tee(t)
      svc = service(repo)

      8.times do |i|
        m = enroll(member(id: "mp#{i}", handicap_index: BigDecimal('15.0')))
        # 比赛日前的指数快照:开场时指数 15.0(PCC 的统计基准)
        repo.upsert_index_snapshot(m.id, Date.new(2026, 3, 31), BigDecimal('15.0'))
        # par4 洞打 5(全不封顶:NDB=4+2+让杆≥6),AGS=90
        svc.upload_score(member_id: m.id, tee_id: t.id,
                         played_on: '2026-04-01', raw_holes: raw_holes(t, 5))
      end

      pcc = svc.recalculate_pcc(course_id: 'cpcc', played_on: '2026-04-01')
      expect(pcc).to eq 3

      card = repo.scorecards_for_course_day('cpcc', Date.new(2026, 4, 1)).first
      expect(card.pcc).to eq 3
      # 微分 = 90 − 72 − 3 = 15.0(PCC 为正抵消场况造成的杆数虚高)
      expect(card.differential).to eq BigDecimal('15.0')
      # 合成微分被联动刷新到会员的有效微分口径
      expect(repo.recent_differentials(card.member_id).first.differential)
        .to eq BigDecimal('15.0')
    end

    it '样本不足时 PCC 维持 0 且幂等' do
      member = enroll(member(handicap_index: BigDecimal('15.0')))
      svc = service(repo)
      svc.upload_score(member_id: member.id, tee_id: tee.id,
                       played_on: '2026-04-01', raw_holes: raw_holes(tee, 6))

      expect(svc.recalculate_pcc(course_id: tee.course_id,
                                 played_on: '2026-04-01')).to eq 0
      expect(svc.recalculate_pcc(course_id: tee.course_id,
                                 played_on: '2026-04-01')).to eq 0
    end

    it '九洞卡使用九洞 PCC(18 洞的一半),配对合成微分联动刷新' do
      # 18 洞发球台提供 PCC 样本;九洞发球台同属一个球场,共享当日 PCC。
      t18 = tee_18(id: 'tee18-pcc', course_id: 'cshared',
                   course_rating: 72.0, slope_rating: 113)
      t9 = tee_9(id: 'tee9-pcc', course_id: 'cshared',
                 course_rating: 36.0, slope_rating: 113)
      repo.save_tee(t18)
      repo.save_tee(t9)
      svc = service(repo)

      # 8 张 18 洞卡:HI 15.0、AGS 90 ⇒ 原始微分 18,中位差 +3 ⇒ PCC +3
      8.times do |i|
        m = enroll(member(id: "mp#{i}", handicap_index: BigDecimal('15.0')))
        repo.upsert_index_snapshot(m.id, Date.new(2026, 3, 31), BigDecimal('15.0'))
        svc.upload_score(member_id: m.id, tee_id: t18.id,
                         played_on: '2026-04-01', raw_holes: raw_holes(t18, 5))
      end

      # 另一名会员当天连打两场九洞(同日前后九),完成配对
      m9 = enroll(member(id: 'm9', handicap_index: BigDecimal('15.0')))
      repo.upsert_index_snapshot(m9.id, Date.new(2026, 3, 31), BigDecimal('15.0'))
      c1 = svc.upload_score(member_id: m9.id, tee_id: t9.id,
                            played_on: '2026-04-01', raw_holes: raw_holes(t9, 6))
      svc.upload_score(member_id: m9.id, tee_id: t9.id,
                       played_on: '2026-04-01', raw_holes: raw_holes(t9, 6))

      expect(svc.recalculate_pcc(course_id: 'cshared',
                                 played_on: '2026-04-01')).to eq 3

      reloaded = repo.find_scorecard(c1.id)
      expect(reloaded.pcc).to eq Rational(3, 2)
      # AGS=54,九洞微分 = 54 − 36 − 1.5 = 16.5
      expect(reloaded.differential).to eq BigDecimal('16.5')

      hs = repo.recent_differentials(m9.id).first
      expect(hs.scorecard_ids.size).to eq 2
      # 合成微分 = 16.5 + 16.5 = 33.0
      expect(hs.differential).to eq BigDecimal('33.0')
    end
  end

  describe '软帽/硬帽在服务链路中生效(规则 5.8)' do
    # 直接播种历史:20 场相同微分 + 过去 12 个月内的 LHI 快照。
    def seed_history(member_id, differential, lhi, lhi_date)
      20.times do |i|
        repo.save_handicap_score(
          WHS::HandicapScore.new(
            id: "hs_seed_#{member_id}_#{i}", member_id: member_id,
            scorecard_ids: [], differential: differential,
            played_on: lhi_date - 30 + i, created_seq: repo.next_seq
          )
        )
      end
      repo.upsert_index_snapshot(member_id, lhi_date, lhi)
    end

    it '软帽:超 LHI 3 杆以上部分减半' do
      member = enroll(member(handicap_index: BigDecimal('10.0')))
      seed_history(member.id, BigDecimal('16.0'), BigDecimal('10.0'), Date.new(2026, 1, 1))
      svc = service(repo)

      # 再传一场不影响前 20 场最低 8 场的卡(最近 20 场窗口仍为 16.0 ×20)
      svc.upload_score(member_id: member.id, tee_id: tee.id,
                       played_on: '2026-06-01', raw_holes: raw_holes(tee, 6))

      # raw = 16.0,软帽 = 10 + 3 + 3/2 = 14.5
      expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('14.5')
    end

    it '硬帽:截断在 LHI + 5' do
      member = enroll(member(handicap_index: BigDecimal('10.0')))
      seed_history(member.id, BigDecimal('20.0'), BigDecimal('10.0'), Date.new(2026, 1, 1))
      svc = service(repo)

      svc.upload_score(member_id: member.id, tee_id: tee.id,
                       played_on: '2026-06-01', raw_holes: raw_holes(tee, 6))

      expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('15.0')
    end

    it '超过 12 个月的 LHI 快照不再约束当前指数' do
      member = enroll(member(handicap_index: BigDecimal('10.0')))
      seed_history(member.id, BigDecimal('16.0'), BigDecimal('10.0'), Date.new(2024, 6, 1))
      svc = service(repo)

      svc.upload_score(member_id: member.id, tee_id: tee.id,
                       played_on: '2026-06-01', raw_holes: raw_holes(tee, 6))

      # 窗口外无 LHI => 不触发帽,指数就是 16.0
      expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('16.0')
    end
  end
end
