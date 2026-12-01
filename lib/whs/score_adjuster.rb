# frozen_string_literal: true

module WHS
  # 规则 3.1 逐洞成绩调整(封顶)。
  # 每洞最高采用杆数 = 净双柏忌 NDB = par + 2 + 该洞让杆。
  # 让杆为负(+差点球员)时 NDB 可能低于 par,按公式照常执行。
  module ScoreAdjuster
    module_function

    # raw_holes: { hole_number => 实际杆数 }
    # strokes_by_hole: { hole_number => 让杆(可为负) }
    # 返回 [调整后每洞杆数 Hash, 调整后总杆 AGS]
    def adjust(raw_holes, strokes_by_hole, holes)
      adjusted = {}
      holes.each do |hole|
        raw = raw_holes.fetch(hole.number)
        net_double_bogey = hole.par + 2 + strokes_by_hole.fetch(hole.number)
        adjusted[hole.number] = [raw, net_double_bogey].min
      end
      [adjusted, adjusted.each_value.sum]
    end
  end
end
