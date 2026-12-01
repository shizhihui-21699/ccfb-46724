# frozen_string_literal: true

RSpec.describe WHS::Rounding do
  describe '.round1' do
    it '0.05 一律向上进位' do
      expect(described_class.round1('12.35')).to eq BigDecimal('12.4')
      expect(described_class.round1('12.349')).to eq BigDecimal('12.3')
      expect(described_class.round1('12.05')).to eq BigDecimal('12.1')
    end

    it '负数的 0.05 向正无穷方向进' do
      expect(described_class.round1('-1.25')).to eq BigDecimal('-1.2')
      expect(described_class.round1('-1.26')).to eq BigDecimal('-1.3')
    end

    it '接受 Rational/BigDecimal/整数' do
      expect(described_class.round1(Rational(1235, 100))).to eq BigDecimal('12.4')
      expect(described_class.round1(BigDecimal('8.0'))).to eq BigDecimal('8.0')
      expect(described_class.round1(9)).to eq BigDecimal('9.0')
    end
  end

  describe '.round_int' do
    it '0.5 向上取整' do
      expect(described_class.round_int('1.5')).to eq 2
      expect(described_class.round_int('1.4999')).to eq 1
      expect(described_class.round_int('-1.5')).to eq(-1)
    end
  end
end
