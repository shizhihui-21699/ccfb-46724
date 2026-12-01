# frozen_string_literal: true

RSpec.describe WHS::CourseHandicap do
  # 规则 6.1 官方例:HI 18.4,坡度 130,CR 72.3,par 72
  # 18.4 × 130/113 + (72.3 − 72) = 21.47 ≈ 21
  it '按规则 6.1 公式计算 18 洞球场差点' do
    tee = tee_18(course_rating: 72.3, slope_rating: 130)
    expect(described_class.calculate(BigDecimal('18.4'), tee)).to eq 21
  end

  it '无指数会员按 0 处理' do
    tee = tee_18(course_rating: 71.5, slope_rating: 132)
    expect(described_class.calculate(nil, tee)).to eq 0
  end

  it '高难度发球台可产生正修正(CR 高于 par)' do
    tee = tee_18(course_rating: 75.0, slope_rating: 113)
    # HI 10 × 1 + (75 − 72) = 13
    expect(described_class.calculate(BigDecimal('10.0'), tee)).to eq 13
  end

  it '九洞代入九洞评级(规则 6.2)' do
    tee = tee_9(course_rating: 35.6, slope_rating: 120)
    # 10.0 × 120/113 + (35.6 − 36) = 10.619... − 0.4 = 10.22 ≈ 10
    expect(described_class.calculate(BigDecimal('10.0'), tee)).to eq 10
  end

  it '+差点(负 HI)可得到负球场差点' do
    tee = tee_18(course_rating: 71.5, slope_rating: 113)
    # -2.0 + (-0.5) = -2.5 → half up → -2
    expect(described_class.calculate(BigDecimal('-2.0'), tee)).to eq(-2)
  end
end

RSpec.describe WHS::StrokeAllocation do
  it '正差点让杆优先给 SI 最低的洞' do
    tee = tee_18
    strokes = described_class.allocate(3, tee.holes)
    expect(strokes.values_at(1, 2, 3)).to eq [1, 1, 1]
    expect(strokes[4]).to eq 0
    expect(strokes.values.sum).to eq 3
  end

  it '超过 18 杆时低 SI 洞拿第二轮让杆' do
    tee = tee_18
    strokes = described_class.allocate(20, tee.holes)
    expect(strokes[1]).to eq 2
    expect(strokes[2]).to eq 2
    expect(strokes[3]).to eq 1
    expect(strokes[18]).to eq 1
    expect(strokes.values.sum).to eq 20
  end

  it '负差点从 SI 最高的洞开始倒扣' do
    tee = tee_18
    strokes = described_class.allocate(-3, tee.holes)
    expect(strokes.values_at(18, 17, 16)).to eq [-1, -1, -1]
    expect(strokes[1]).to eq 0
    expect(strokes.values.sum).to eq(-3)
  end

  it '九洞按该九洞内部 SI 1..9 分配' do
    tee = tee_9
    strokes = described_class.allocate(12, tee.holes)
    expect(strokes[1]).to eq 2
    expect(strokes[2]).to eq 2
    expect(strokes[3]).to eq 2
    expect(strokes[9]).to eq 1
  end
end

RSpec.describe WHS::ScoreAdjuster do
  it '超过净双柏忌的洞被封顶,其余保留实际杆数' do
    tee = tee_18
    # CH 3:SI 1-3 各 1 让杆。全打 8 杆:
    # SI1-3 的 NDB = 4+2+1 = 7,其余 NDB = 6
    strokes = WHS::StrokeAllocation.allocate(3, tee.holes)
    adjusted, ags = described_class.adjust(raw_holes(tee, 8), strokes, tee.holes)
    expect(adjusted.values_at(1, 2, 3)).to eq [7, 7, 7]
    expect(adjusted[4]).to eq 6
    expect(ags).to eq(3 * 7 + 15 * 6)
  end

  it '低杆洞不受封顶影响' do
    tee = tee_18
    strokes = WHS::StrokeAllocation.allocate(0, tee.holes)
    raw = raw_holes(tee, 4).merge(1 => 2) # 抓鸟
    adjusted, ags = described_class.adjust(raw, strokes, tee.holes)
    expect(adjusted[1]).to eq 2
    expect(ags).to eq(2 + 17 * 4)
  end

  it '负让杆洞的净双柏忌低于 par' do
    tee = tee_18
    # CH -1:SI 18 倒扣 1,该洞 NDB = 4+2-1 = 5
    strokes = WHS::StrokeAllocation.allocate(-1, tee.holes)
    raw = raw_holes(tee, 7)
    adjusted, = described_class.adjust(raw, strokes, tee.holes)
    expect(adjusted[18]).to eq 5
    expect(adjusted[1]).to eq 6
  end
end
