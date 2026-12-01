# frozen_string_literal: true

RSpec.describe WHS::MemoryRepository do
  let(:repo) { described_class.new }

  describe '#recent_differentials' do
    it '按日期与生成次序排序,并只保留最近 20 场' do
      25.times do |i|
        repo.save_handicap_score(
          WHS::HandicapScore.new(
            id: "hs#{i}", member_id: 'm1', scorecard_ids: [],
            differential: BigDecimal("#{i}.0"),
            played_on: Date.new(2026, 1, 1) + i, created_seq: repo.next_seq
          )
        )
      end

      recent = repo.recent_differentials('m1', 20)
      expect(recent.size).to eq 20
      expect(recent.first.differential).to eq BigDecimal('5.0')
      expect(recent.last.differential).to eq BigDecimal('24.0')
    end

    it '同日多张卡按上传生成次序排列' do
      3.times do |i|
        repo.save_handicap_score(
          WHS::HandicapScore.new(
            id: "hs#{i}", member_id: 'm1', scorecard_ids: [],
            differential: BigDecimal("#{i}.0"),
            played_on: Date.new(2026, 1, 1), created_seq: repo.next_seq
          )
        )
      end
      expect(repo.recent_differentials('m1').map(&:differential))
        .to eq [BigDecimal('0.0'), BigDecimal('1.0'), BigDecimal('2.0')]
    end
  end

  describe '#low_index_on / #index_before' do
    before do
      repo.upsert_index_snapshot('m1', Date.new(2025, 6, 1), BigDecimal('9.0'))
      repo.upsert_index_snapshot('m1', Date.new(2026, 1, 1), BigDecimal('10.0'))
      repo.upsert_index_snapshot('m1', Date.new(2026, 3, 1), BigDecimal('11.0'))
    end

    it 'LHI 取 12 个月窗口内最低值' do
      # 2025-06-01 相对 2026-06-01 恰在窗口边界(cutoff = 2025-06-02? 365 天)
      expect(repo.low_index_on('m1', Date.new(2026, 6, 1))).to eq BigDecimal('9.0')
      expect(repo.low_index_on('m1', Date.new(2026, 2, 1))).to eq BigDecimal('9.0')
    end

    it '窗口外的快照不参与 LHI' do
      expect(repo.low_index_on('m1', Date.new(2025, 12, 1))).to eq BigDecimal('9.0')
      expect(repo.low_index_on('m1', Date.new(2025, 5, 1))).to be_nil
    end

    it 'index_before 严格早于给定日期,供 PCC 取开场指数' do
      expect(repo.index_before('m1', Date.new(2026, 3, 1))).to eq BigDecimal('10.0')
      expect(repo.index_before('m1', Date.new(2026, 1, 1))).to eq BigDecimal('9.0')
      expect(repo.index_before('m1', Date.new(2025, 1, 1))).to be_nil
    end

    it '同日快照 upsert 而不是新增' do
      repo.upsert_index_snapshot('m1', Date.new(2026, 3, 1), BigDecimal('11.5'))
      expect(repo.low_index_on('m1', Date.new(2026, 3, 1))).to eq BigDecimal('9.0')
      expect(repo.index_snapshots.count { |s| s.date == Date.new(2026, 3, 1) }).to eq 1
    end
  end
end
