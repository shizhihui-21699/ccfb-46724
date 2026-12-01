# frozen_string_literal: true

module WHS
  # 内存仓储。生产环境用 ActiveRecord 适配器实现同样的方法集合即可,
  # 领域服务不感知持久化细节。所有写方法返回带 id 的实体。
  class MemoryRepository
    attr_reader :members, :tees, :scorecards, :handicap_scores, :index_snapshots

    def initialize
      @members = {}
      @tees = {}
      @scorecards = {}
      @handicap_scores = {}
      @index_snapshots = []
      @seq = 0
    end

    def next_seq
      @seq += 1
    end

    # ---- 会员 ----
    def save_member(member)
      @members[member.id] = member
      member
    end

    def find_member(id)
      @members.fetch(id) { raise NotFoundError, "会员不存在: #{id}" }
    end

    # ---- 发球台 ----
    def save_tee(tee)
      @tees[tee.id] = tee
      tee
    end

    def find_tee(id)
      @tees.fetch(id) { raise NotFoundError, "发球台不存在: #{id}" }
    end

    # ---- 记分卡 ----
    def save_scorecard(card)
      @scorecards[card.id] = card
      card
    end

    def find_scorecard(id)
      @scorecards.fetch(id) { raise NotFoundError, "记分卡不存在: #{id}" }
    end

    def scorecards_for_course_day(course_id, played_on)
      @scorecards.values.select do |c|
        c.uploaded_at && @tees[c.tee_id]&.course_id == course_id &&
          c.played_on == played_on
      end
    end

    # 同一会员尚未配对的九洞卡,按上传先后取最早一张(FIFO)。
    def pending_nine_hole_card(member_id)
      @scorecards.values
                 .select { |c| c.member_id == member_id && c.nine_hole? && c.paired_with_id.nil? }
                 .min_by(&:uploaded_at)
    end

    # ---- 有效微分(指数口径)----
    def save_handicap_score(hs)
      @handicap_scores[hs.id] = hs
      hs
    end

    def all_handicap_scores
      @handicap_scores.values
    end

    def handicap_scores_for(member_id)
      @handicap_scores.values
                      .select { |hs| hs.member_id == member_id }
                      .sort_by { |hs| [hs.played_on, hs.created_seq] }
    end

    # 最近 20 场:按比赛日期排序,同日按生成次序(上传先后)。
    def recent_differentials(member_id, limit = 20)
      handicap_scores_for(member_id).last(limit)
    end

    # ---- 指数快照 ----
    def upsert_index_snapshot(member_id, date, handicap_index)
      existing = @index_snapshots.find { |s| s.member_id == member_id && s.date == date }
      if existing
        existing.handicap_index = handicap_index
      else
        @index_snapshots << IndexSnapshot.new(
          member_id: member_id, date: date, handicap_index: handicap_index
        )
      end
    end

    # 规则 5.8:过去 12 个月(含当日)窗口内的最低指数。
    # nil 快照表示当日尚无指数(不足 3 场),不参与 LHI 候选。
    def low_index_on(member_id, date)
      cutoff = date - 365
      @index_snapshots
        .select { |s| s.member_id == member_id && s.date >= cutoff && s.date <= date }
        .map(&:handicap_index)
        .compact
        .min
    end

    # PCC 统计口径:比赛日之前最近一次指数快照(开场时指数)。
    # 当日上传造成的指数变化不得参与当日 PCC,避免自引用。
    def index_before(member_id, date)
      @index_snapshots
        .select { |s| s.member_id == member_id && s.date < date && !s.handicap_index.nil? }
        .max_by(&:date)
        &.handicap_index
    end
  end
end
