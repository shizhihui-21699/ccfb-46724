# frozen_string_literal: true

# 端到端演示:从零搭建发球台/会员,逐洞上传,观察封顶、九洞配对、指数演进与 PCC。
# 运行:ruby -Ilib examples/demo.rb
require 'whs'
require 'bigdecimal'

repo = WHS::MemoryRepository.new
svc = WHS::HandicapService.new(repo, clock: -> { Time.new(2026, 6, 1, 10, 0, 0) })

# ---- 1. 定义一组 18 洞发球台(全 par 4,SI 按洞号 1..18)----
holes = Array.new(18) { |i| WHS::Hole.new(number: i + 1, par: 4, stroke_index: i + 1) }
tee = WHS.build_tee(
  id: 'blue', course_id: 'shanhai', name: '蓝梯',
  holes: holes, course_rating: BigDecimal('71.5'), slope_rating: 132
)
repo.save_tee(tee)

# ---- 2. 新会员(尚无指数)上传三场球 ----
member = repo.save_member(WHS::Member.new(id: 'm1', name: '李四', handicap_index: nil))
3.times do |i|
  card = svc.upload_score(
    member_id: 'm1', tee_id: 'blue',
    played_on: Date.new(2026, 5, 1 + i),
    raw_holes: Hash[holes.map { |h| [h.number, 7] }]
  )
  puts "第 #{i + 1} 场:CH=#{card.course_handicap} " \
       "封顶后总杆=#{card.adjusted_gross_score} 微分=#{card.differential}"
end
puts "三场后指数(规则 5.9:最低微分 − 2)= #{repo.find_member('m1').handicap_index}"

# ---- 3. 九洞卡:第一张挂起,第二张到场后合成一场 ----
nine_holes = Array.new(9) { |i| WHS::Hole.new(number: i + 1, par: 4, stroke_index: i + 1) }
tee9 = WHS.build_tee(
  id: 'front9', course_id: 'shanhai', name: '前九',
  holes: nine_holes, course_rating: BigDecimal('35.6'), slope_rating: 120
)
repo.save_tee(tee9)

first9 = svc.upload_score(
  member_id: 'm1', tee_id: 'front9', played_on: Date.new(2026, 5, 10),
  raw_holes: Hash[nine_holes.map { |h| [h.number, 5] }]
)
puts "首张九洞卡配对状态:#{first9.paired_with_id.nil? ? '挂起等待下一张' : '已配对'}"

second9 = svc.upload_score(
  member_id: 'm1', tee_id: 'front9', played_on: Date.new(2026, 5, 17),
  raw_holes: Hash[nine_holes.map { |h| [h.number, 5] }]
)
combined = repo.recent_differentials('m1').last
puts "第二张九洞卡后合成微分=#{combined.differential}(日期取后一张: #{combined.played_on})"

# ---- 4. 日终 PCC(需要同场同日 >= 8 张 18 洞卡才会非 0)----
pcc = svc.recalculate_pcc(course_id: 'shanhai', played_on: Date.new(2026, 5, 1))
puts "样本不足时 PCC=#{pcc}(默认 0,微分不受影响)"
puts "当前会员指数: #{repo.find_member('m1').handicap_index}"
