# frozen_string_literal: true

RSpec.describe WHS::DifferentialCalculator do
  it '规则 5.2 官方口径:113/坡度 × (AGS − CR − PCC)' do
    tee = tee_18(course_rating: 71.5, slope_rating: 132)
    # 113/132 × (85 − 71.5) = 11.5568... → 11.6
    expect(described_class.differential(85, tee, 0)).to eq BigDecimal('11.6')
  end

  it 'PCC 为正(场况难)压低微分,为负抬高微分' do
    tee = tee_18(course_rating: 72.0, slope_rating: 113)
    expect(described_class.differential(90, tee, 2)).to eq BigDecimal('16.0')
    expect(described_class.differential(90, tee, 0)).to eq BigDecimal('18.0')
    expect(described_class.differential(90, tee, -1)).to eq BigDecimal('19.0')
  end

  it '九洞微分使用九洞评级' do
    tee = tee_9(course_rating: 35.6, slope_rating: 120)
    # 113/120 × (42 − 35.6) = 6.026 → 6.0
    expect(described_class.differential(42, tee, 0)).to eq BigDecimal('6.0')
  end

  it 'raw_differential 返回未舍入 Rational' do
    tee = tee_18(course_rating: 72.0, slope_rating: 113)
    expect(described_class.raw_differential(90, tee, 0)).to eq Rational(18)
  end
end

RSpec.describe WHS::NineHolePairer do
  it '两张九洞微分相加并保留 1 位' do
    expect(described_class.combine(BigDecimal('6.0'), BigDecimal('7.2')))
      .to eq BigDecimal('13.2')
  end

  it '相加后再次舍入(0.05 进位)' do
    expect(described_class.combine(BigDecimal('6.25'), BigDecimal('7.30')))
      .to eq BigDecimal('13.6')
  end
end

RSpec.describe WHS::PccCalculator do
  let(:calc) { described_class.new }

  def entry(diff, hi)
    { raw_differential: WHS::Rounding.to_r(diff), handicap_index: hi }
  end

  it '不足 8 张卡返回 0' do
    entries = Array.new(7) { entry(20, BigDecimal('15.0')) }
    expect(calc.calculate(entries)).to eq 0
  end

  it '中位数接近 0 返回 0' do
    entries = Array.new(8) { |i| entry(15.0 + (i - 4) * 0.1, BigDecimal('15.0')) }
    expect(calc.calculate(entries)).to eq 0
  end

  it '场况偏难给出正 PCC' do
    entries = Array.new(8) { entry(17.2, BigDecimal('15.0')) } # 中位差 +2.2 → +2
    expect(calc.calculate(entries)).to eq 2
  end

  it '极端困难截断在 +3' do
    entries = Array.new(8) { entry(20.0, BigDecimal('15.0')) }
    expect(calc.calculate(entries)).to eq 3
  end

  it '场况偏易给出 -1' do
    entries = Array.new(8) { entry(13.5, BigDecimal('15.0')) } # -1.5 → -1
    expect(calc.calculate(entries)).to eq(-1)
  end

  it '无指数会员的卡不参与统计' do
    entries = Array.new(7) { entry(20, BigDecimal('15.0')) } << entry(20, nil)
    expect(calc.calculate(entries)).to eq 0
  end

  it '偶数样本取两中间值的平均' do
    # 4 个 +1.0、4 个 +2.0 ⇒ 中位 1.5 ⇒ 落在 +1 档(超出 1.5 才进 +2)
    entries = Array.new(4) { entry(16.0, BigDecimal('15.0')) } +
              Array.new(4) { entry(17.0, BigDecimal('15.0')) }
    expect(calc.calculate(entries)).to eq 1
  end

  it '阈值带边界:0.5 仍在 0 档,略超 0.5 才进 +1;2.5 进 +3' do
    expect(calc.calculate(Array.new(8) { entry(15.5, BigDecimal('15.0')) })).to eq 0
    expect(calc.calculate(Array.new(8) { entry(15.6, BigDecimal('15.0')) })).to eq 1
    expect(calc.calculate(Array.new(8) { entry(17.5, BigDecimal('15.0')) })).to eq 3
  end

  it '阈值带边界:-1.0 恰好进 -1' do
    expect(calc.calculate(Array.new(8) { entry(14.0, BigDecimal('15.0')) })).to eq(-1)
  end
end
