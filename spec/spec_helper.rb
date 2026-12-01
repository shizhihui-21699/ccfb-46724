# frozen_string_literal: true

require 'whs'

RSpec.configure do |config|
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
  config.order = :random
end

module Factories
  module_function

  # 构造一个标准 18 洞发球台:默认全 par 4(总 par 72),SI 按洞号 1..18。
  def tee_18(id: 'tee18', course_id: 'c1', name: '蓝梯',
             course_rating: 71.5, slope_rating: 132, pars: nil)
    pars ||= Array.new(18, 4)
    holes = pars.each_with_index.map do |par, i|
      WHS::Hole.new(number: i + 1, par: par, stroke_index: i + 1)
    end
    WHS.build_tee(
      id: id, course_id: course_id, name: name, holes: holes,
      course_rating: course_rating, slope_rating: slope_rating
    )
  end

  # 标准 9 洞发球台:默认全 par 4(总 par 36),SI 为该九洞内部的 1..9。
  def tee_9(id: 'tee9', course_id: 'c9', name: '前九',
            course_rating: 35.6, slope_rating: 120, pars: nil)
    pars ||= Array.new(9, 4)
    holes = pars.each_with_index.map do |par, i|
      WHS::Hole.new(number: i + 1, par: par, stroke_index: i + 1)
    end
    WHS.build_tee(
      id: id, course_id: course_id, name: name, holes: holes,
      course_rating: course_rating, slope_rating: slope_rating
    )
  end

  def member(id: 'm1', name: '张三', handicap_index: nil)
    WHS::Member.new(id: id, name: name, handicap_index: handicap_index)
  end

  def raw_holes(tee, score_or_map)
    tee.holes.each_with_object({}) do |hole, memo|
      memo[hole.number] =
        score_or_map.is_a?(Hash) ? score_or_map.fetch(hole.number) : score_or_map
    end
  end

  def service(repo)
    t0 = Time.new(2026, 1, 1, 9, 0, 0)
    clock = -> { t0 }
    WHS::HandicapService.new(repo, clock: clock)
  end
end

RSpec.configure do |config|
  config.include Factories
end
