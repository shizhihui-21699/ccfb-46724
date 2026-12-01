# frozen_string_literal: true

module WHS
  class Error < StandardError; end
  class ValidationError < Error; end
  class NotFoundError < Error; end
  class StateError < Error; end

  # 单个球洞。stroke_index 即难度序号(SI):
  # 18 洞发球台取值 1..18,9 洞发球台取值 1..9(该九洞内部的排序)。
  Hole = Struct.new(:number, :par, :stroke_index, keyword_init: true)

  # 一组发球台(tee set)。9 洞与 18 洞通用,评级为该组洞数对应的评级。
  Tee = Struct.new(:id, :course_id, :name, :holes,
                   :course_rating, :slope_rating, keyword_init: true) do
    def course_par
      holes.sum(&:par)
    end

    def nine_hole?
      holes.size == 9
    end
  end

  # 会员。handicap_index 为 nil 表示尚无指数(不足 3 场有效微分)。
  Member = Struct.new(:id, :name, :handicap_index, keyword_init: true)

  # 会员上传的原始记分卡(逐洞杆数,封顶前后均留痕)。
  # adjusted_holes 存放每洞封顶后采用的杆数;
  # pcc 为最终采用的当日球场条件调整值(九洞存九洞 PCC);
  # paired_with_id 指向与其配对成一场的另一张九洞卡。
  Scorecard = Struct.new(
    :id, :member_id, :tee_id, :played_on, :uploaded_at,
    :raw_holes, :adjusted_holes, :course_handicap, :strokes_by_hole,
    :differential, :pcc, :paired_with_id,
    keyword_init: true
  ) do
    def nine_hole?
      raw_holes.size == 9
    end

    def adjusted_gross_score
      adjusted_holes.each_value.sum
    end
  end

  # 进入指数计算口径的一场有效微分(18 洞)。
  # 九洞卡自身不直接生成 HandicapScore,只有两张九洞卡配对后才合成一条。
  HandicapScore = Struct.new(
    :id, :member_id, :scorecard_ids, :differential, :played_on, :created_seq,
    keyword_init: true
  )

  # 某会员某日的指数快照,用于计算"过去 12 个月最低指数(LHI)"。
  IndexSnapshot = Struct.new(:member_id, :date, :handicap_index, keyword_init: true)
end
