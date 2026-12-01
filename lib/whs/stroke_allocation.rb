# frozen_string_literal: true

module WHS
  # 规则 6.1b/附录 E:按球场差点把让杆(strokes received / 负值让杆)
  # 依据难度序号(Stroke Index)分配到每个洞,得到每洞实际让杆数。
  #
  # 正球场差点:让杆优先给 SI 最低的洞;超过洞数后按 SI 循环再发一轮
  # (例如 20 杆 / 18 洞:SI 1、2 各得 2 杆,其余各 1 杆)。
  # 负球场差点(+差点球员):从 SI 最高的洞开始倒扣,同样按轮次循环。
  module StrokeAllocation
    module_function

    # 返回 { hole_number => 该洞让杆数(可为负) }
    def allocate(course_handicap, holes)
      n = holes.size
      by_si = holes.sort_by(&:stroke_index)

      full_rounds = course_handicap.abs / n
      remainder = course_handicap.abs % n
      sign = course_handicap >= 0 ? 1 : -1

      # 正差点取 SI 最小的若干洞;负差点取 SI 最大的若干洞
      extra_set =
        if course_handicap >= 0
          by_si.first(remainder).map(&:number)
        else
          by_si.last(remainder).map(&:number)
        end

      holes.each_with_object({}) do |hole, memo|
        strokes = full_rounds + (extra_set.include?(hole.number) ? 1 : 0)
        memo[hole.number] = sign * strokes
      end
    end
  end
end
