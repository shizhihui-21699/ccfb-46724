# frozen_string_literal: true

RSpec.describe WHS::IndexCalculator do
  let(:calc) { described_class.new }

  describe '#raw_index(规则 5.9 表)' do
    it '不足 3 场返回 nil' do
      expect(calc.raw_index([BigDecimal('10.0')])).to be_nil
      expect(calc.raw_index([])).to be_nil
    end

    it '3 场:最低 1 场再减 2' do
      # 最低 8.0 − 2 = 6.0
      diffs = [BigDecimal('8.0'), BigDecimal('12.0'), BigDecimal('15.0')]
      expect(calc.raw_index(diffs)).to eq BigDecimal('6.0')
    end

    it '4 场:最低 1 场再减 1' do
      diffs = [BigDecimal('8.0'), BigDecimal('9.0'), BigDecimal('12.0'), BigDecimal('15.0')]
      expect(calc.raw_index(diffs)).to eq BigDecimal('7.0')
    end

    it '5 场:最低 1 场,无修正' do
      diffs = [BigDecimal('8.0'), BigDecimal('9.0'), BigDecimal('10.0'),
               BigDecimal('12.0'), BigDecimal('15.0')]
      expect(calc.raw_index(diffs)).to eq BigDecimal('8.0')
    end

    it '6 场:最低 2 场平均再减 1' do
      diffs = [BigDecimal('8.0'), BigDecimal('10.0'), BigDecimal('11.0'),
               BigDecimal('12.0'), BigDecimal('14.0'), BigDecimal('15.0')]
      # (8 + 10)/2 − 1 = 8.0
      expect(calc.raw_index(diffs)).to eq BigDecimal('8.0')
    end

    it '8 场:最低 2 场平均' do
      diffs = [8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0].map(&:to_d)
      expect(calc.raw_index(diffs)).to eq BigDecimal('8.5')
    end

    it '19 场取最低 7 场平均,20 场取最低 8 场平均' do
      diffs19 = (1..19).map { |i| BigDecimal(i.to_s) }
      # 最低 7 场 1..7 平均 = 4.0
      expect(calc.raw_index(diffs19)).to eq BigDecimal('4.0')

      diffs20 = (1..20).map { |i| BigDecimal(i.to_s) }
      # 最低 8 场 1..8 平均 = 4.5
      expect(calc.raw_index(diffs20)).to eq BigDecimal('4.5')
    end

    it '超过 20 场由仓储先截断,计算器只处理入参' do
      diffs = Array.new(20) { BigDecimal('10.0') }
      expect(calc.raw_index(diffs)).to eq BigDecimal('10.0')
    end
  end

  describe '#apply_cap(规则 5.8)' do
    it '无 LHI(新会员)不触发帽' do
      expect(calc.apply_cap(BigDecimal('18.0'), nil)).to eq BigDecimal('18.0')
    end

    it '高出 LHI 不超过 3 杆不调整' do
      expect(calc.apply_cap(BigDecimal('13.0'), BigDecimal('10.0'))).to eq BigDecimal('13.0')
      expect(calc.apply_cap(BigDecimal('12.9'), BigDecimal('10.0'))).to eq BigDecimal('12.9')
    end

    it '软帽:高出 3 杆以上的部分减半' do
      # 原始 16.0,LHI 10.0,超出 6.0;10 + 3 + 3/2 = 14.5
      expect(calc.apply_cap(BigDecimal('16.0'), BigDecimal('10.0'))).to eq BigDecimal('14.5')
    end

    it '硬帽:任何情况下不超过 LHI + 5' do
      # 原始 20.0,LHI 10.0;软帽应为 10+3+7/2=16.5,硬帽截断到 15.0
      expect(calc.apply_cap(BigDecimal('20.0'), BigDecimal('10.0'))).to eq BigDecimal('15.0')
    end

    it '软帽结果保留 1 位小数' do
      # 原始 14.3,LHI 10.0:10 + 3 + 1.3/2 = 13.65 → 13.7(0.05 进位)
      expect(calc.apply_cap(BigDecimal('14.3'), BigDecimal('10.0'))).to eq BigDecimal('13.7')
    end

    it '指数下降时不触发帽,LHI 机制只限制异常升高' do
      expect(calc.apply_cap(BigDecimal('9.2'), BigDecimal('10.0'))).to eq BigDecimal('9.2')
    end

    it '恰好高出 3 杆不触发软帽(边界)' do
      expect(calc.apply_cap(BigDecimal('13.0'), BigDecimal('10.0'))).to eq BigDecimal('13.0')
    end

    it '软帽与硬帽的临界点:超出 7 杆时两者重合于 LHI+5' do
      # 软帽:10 + 3 + 4 = 17.0;硬帽:15.0,硬帽生效
      expect(calc.apply_cap(BigDecimal('17.0'), BigDecimal('10.0'))).to eq BigDecimal('15.0')
    end
  end
end
