# frozen_string_literal: true

RSpec.describe 'WHS 端到端:会员 20 场完整成长链路' do
  let(:repo) { WHS::MemoryRepository.new }
  let(:svc) { service(repo) }

  # 坡度 113、CR 72.0、par 72,且让杆不足以改变封顶时,
  # 微分与总杆呈线性:微分 = AGS − 72,便于手算预期。
  let(:tee) do
    tee_18(id: 'tee-linear', course_id: 'cl',
           course_rating: 72.0, slope_rating: 113)
  end

  before { repo.save_tee(tee) }

  def play(member, day, score)
    svc.upload_score(
      member_id: member.id, tee_id: tee.id,
      played_on: "2026-01-#{day}", raw_holes: raw_holes(tee, score)
    )
  end

  it '前 2 场无指数,第 3 场起按 5.9 表演进,第 20 场取最佳 8 场平均' do
    member = repo.save_member(member(handicap_index: nil))

    # 全部洞打 6:无指数时 CH=0,NDB=6,AGS 恒为 108 ⇒ 微分恒为 36.0
    c1 = play(member, 1, 6)
    play(member, 2, 6)
    expect(repo.find_member(member.id).handicap_index).to be_nil

    play(member, 3, 6)
    # 3 场:最低场 36.0 − 2 = 34.0
    expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('34.0')

    play(member, 4, 6)
    # 4 场:36.0 − 1 = 35.0
    expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('35.0')

    play(member, 5, 6)
    # 5 场:36.0,无修正
    expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('36.0')

    # 第 6..20 场微分仍全部 36.0,指数稳定在 36.0;帽不触发(没有异常升高)
    (6..20).each { |d| play(member, d, 6) }
    expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('36.0')
    expect(repo.recent_differentials(member.id).size).to eq 20

    # 第 21 场起,最早的一场滑出最近 20 场窗口,但微分同质,指数不变
    play(member, 21, 6)
    expect(repo.recent_differentials(member.id).size).to eq 20
    expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('36.0')

    # 首张卡的留痕完整可审计
    expect(c1.adjusted_holes.size).to eq 18
    expect(c1.course_handicap).to eq 0
    expect(c1.strokes_by_hole.values.uniq).to eq [0]
  end

  it '异常膨胀的成绩先经逐洞封顶,再被软帽/硬帽约束' do
    # 预置一个指数 10.0 的成熟会员与 LHI 快照
    member = repo.save_member(member(handicap_index: BigDecimal('10.0')))
    repo.upsert_index_snapshot(member.id, Date.new(2025, 12, 31), BigDecimal('10.0'))

    # 播种 20 场微分 16.0 的历史(直接走有效微分口径)
    20.times do |i|
      repo.save_handicap_score(
        WHS::HandicapScore.new(
          id: "seed#{i}", member_id: member.id, scorecard_ids: [],
          differential: BigDecimal('16.0'),
          played_on: Date.new(2025, 12, 1) + i, created_seq: repo.next_seq
        )
      )
    end

    # 上传一张烂卡:每洞打 9。CH 10 时 SI1-10 让 1 杆,NDB=7;SI11-18 NDB=6
    card = play(member, 30, 9)
    expect(card.course_handicap).to eq 10
    expect(card.adjusted_gross_score).to eq(10 * 7 + 8 * 6) # 118
    # 该卡微分 46.0 进入窗口顶掉一场 16.0,最近 20 场 = 19×16.0 + 46.0,
    # 最佳 8 场均为 16.0 ⇒ raw index 16.0;LHI 10.0 ⇒ 软帽 14.5
    expect(repo.find_member(member.id).handicap_index).to eq BigDecimal('14.5')
  end
end
