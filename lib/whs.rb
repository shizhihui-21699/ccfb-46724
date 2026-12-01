# frozen_string_literal: true

require 'bigdecimal'
require 'bigdecimal/util'
require 'date'

require_relative 'whs/rounding'
require_relative 'whs/models'
require_relative 'whs/repositories'
require_relative 'whs/course_handicap'
require_relative 'whs/stroke_allocation'
require_relative 'whs/score_adjuster'
require_relative 'whs/differential_calculator'
require_relative 'whs/pcc_calculator'
require_relative 'whs/nine_hole_pairer'
require_relative 'whs/index_calculator'
require_relative 'whs/handicap_service'

# 世界差点体系(World Handicap System)领域服务入口。
# 纯 Ruby PORO 实现,不依赖 Rails;持久化通过 Repository 抽象,
# 服务端接入时用 ActiveRecord 适配器替换 MemoryRepository 即可。
module WHS
  module_function

  # 带完整校验的发球台构造器,供应用层/测试使用。
  def build_tee(id:, course_id:, name:, holes:, course_rating:, slope_rating:)
    raise ValidationError, '球洞数必须为 9 或 18' unless [9, 18].include?(holes.size)

    unless holes.all? { |h| h.is_a?(Hole) && h.par.is_a?(Integer) && h.par.positive? }
      raise ValidationError, '每洞 par 必须为正整数'
    end

    indexes = holes.map(&:stroke_index).sort
    unless indexes == (1..holes.size).to_a
      raise ValidationError, "难度序号必须恰好覆盖 1..#{holes.size}"
    end

    rating = Rounding.to_r(course_rating)
    raise ValidationError, '球场难度值必须为正' unless rating.positive?
    unless slope_rating.is_a?(Integer) && slope_rating.between?(55, 155)
      raise ValidationError, '坡度值必须为 55..155 的整数'
    end

    Tee.new(
      id: id, course_id: course_id, name: name, holes: holes,
      course_rating: Rounding.round1(rating), slope_rating: slope_rating
    )
  end
end
