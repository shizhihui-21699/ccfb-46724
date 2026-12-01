# WHS 高尔夫差点服务(Ruby)

按 **World Handicap System(WHS,Rules of Handicapping)** 实现的差点指数领域服务。
纯 Ruby PORO,零运行时依赖(仅用标准库 `BigDecimal`/`Rational`/`Date`),
不绑定 Rails;持久化通过 Repository 抽象,生产环境用 ActiveRecord 适配器实现同名方法即可接入。

## 实现的规则对照

| 需求 | WHS 规则 | 实现位置 |
| --- | --- | --- |
| 逐洞净双柏忌封顶 NDB = par + 2 + 让杆 | 规则 3.1 | `score_adjuster.rb` |
| 让杆按难度序号(Stroke Index)分配;+差点从高 SI 倒扣 | 规则 6.1b / 附录 E | `stroke_allocation.rb` |
| 球场差点 CH = HI × 坡度/113 + (CR − par),四舍五入取整 | 规则 6.1/6.2 | `course_handicap.rb` |
| 成绩微分 = 113/坡度 × (AGS − CR − PCC),保留 1 位 | 规则 5.2 | `differential_calculator.rb` |
| 指数取最近 20 场、按 5.9 表取最佳 N 场平均并加修正 | 规则 5.9 | `index_calculator.rb` |
| 软帽:高于 12 个月最低指数(LHI)3 杆以上部分减半 | 规则 5.8.1 | `index_calculator.rb#apply_cap` |
| 硬帽:任何情况下不超过 LHI + 5 | 规则 5.8.2 | 同上 |
| 九洞卡先各自算九洞微分,下一张九洞卡配对合成一场 | 规则 5.1b | `nine_hole_pairer.rb` + `handicap_service.rb` |
| PCC 同日同场 ≥8 张有效卡才计算,区间 −1..+3,九洞取一半 | 规则 5.6 | `pcc_calculator.rb` |
| 全部数值 0.05 / 0.5 向上进位(half up) | 规则 5.2/6.1 | `rounding.rb` |

### 关键设计决策

1. **精确运算**:领域内部全程 `Rational`,仅在对外口径(1 位小数)时转 `BigDecimal`,
   杜绝二进制浮点导致的舍入争议;`Rounding.round1` 实现 WHS 的 half-up(负数的 .05 向 +∞ 进)。
2. **封顶用开场指数**:上传时按会员*当前*指数算 CH 和让杆;卡保存后指数再怎么重算,
   该卡的封顶结果不变(留痕在 `strokes_by_hole`/`adjusted_holes`)。
3. **PCC 两阶段**:上传当日 PCC 未知,先按 0 出微分;日终 `recalculate_pcc` 统一统计、
   回写每张卡的 PCC/微分,并联动重建九洞合成微分与受影响会员指数。
   PCC 统计取*比赛日前*的指数快照(`index_before`),避免当日上传造成自引用。
4. **LHI 快照流**:每次指数变化写一条 `IndexSnapshot`;LHI = 过去 365 天窗口内非空快照最小值。
   新会员(窗口内无指数)不触发任何帽;nil 快照(不足 3 场)不参与 LHI 候选。
5. **九洞配对**:FIFO 挂起队列,合成微分 = 两张九洞微分之和(再做 1 位舍入),
   合成场日期取后一张卡;两张卡可来自不同球场/发球台。
6. **最近 20 场**:按比赛日期、同日按上传次序排序后截断;只有配对完成的 18 洞口径才入指数窗口。

## 目录结构

```
lib/whs.rb                     入口与发球台工厂(含校验)
lib/whs/models.rb              Hole/Tee/Member/Scorecard/HandicapScore/IndexSnapshot
lib/whs/repositories.rb        内存仓储(生产替换为 AR 适配器)
lib/whs/rounding.rb            half-up 舍入、Rational 转换
lib/whs/course_handicap.rb     球场差点(规则 6.1)
lib/whs/stroke_allocation.rb   让杆按 SI 分配(含 +差点)
lib/whs/score_adjuster.rb      净双柏忌逐洞封顶(规则 3.1)
lib/whs/differential_calculator.rb  成绩微分(规则 5.2)
lib/whs/nine_hole_pairer.rb    九洞微分配对(规则 5.1b)
lib/whs/pcc_calculator.rb      当日球场条件计算(规则 5.6)
lib/whs/index_calculator.rb    5.9 取值表 + 5.8 软帽/硬帽
lib/whs/handicap_service.rb    应用服务:上传 / PCC 重算
spec/                          RSpec,67 个用例
examples/demo.rb               可运行的端到端演示
```

## 使用

```ruby
require 'whs'

repo = WHS::MemoryRepository.new
svc  = WHS::HandicapService.new(repo)

holes = Array.new(18) { |i| WHS::Hole.new(number: i + 1, par: 4, stroke_index: i + 1) }
tee = WHS.build_tee(id: 'blue', course_id: 'c1', name: '蓝梯',
                    holes: holes, course_rating: '71.5', slope_rating: 132)
repo.save_tee(tee)
repo.save_member(WHS::Member.new(id: 'm1', name: '李四', handicap_index: nil))

card = svc.upload_score(
  member_id: 'm1', tee_id: 'blue', played_on: '2026-05-01',
  raw_holes: Hash[holes.map { |h| [h.number, 7] }]
)
card.course_handicap        # => 0(无指数)
card.adjusted_gross_score   # => 逐洞封顶后总杆
card.differential           # => BigDecimal,1 位小数

# 日终(同一球场同一天 ≥8 张 18 洞卡时 PCC 才可能非 0)
svc.recalculate_pcc(course_id: 'c1', played_on: '2026-05-01')
```

## 测试

```bash
rake            # 或:
ruby -Ilib path/to/rspec-core/exe/rspec
ruby -Ilib examples/demo.rb
```

## 接入 Rails 的边界

- 用 ActiveRecord 实现 `MemoryRepository` 的方法集合(表结构可直接对应各 Struct 字段,
  `strokes_by_hole`/`adjusted_holes` 等 Hash 用 JSON 列)。
- `recalculate_pcc` 挂日终定时任务;上传接口只调 `upload_score`。
- PCC 阈值带(`pcc_calculator.rb`)按 WHS 公开口径实现为显式分档,
  若球会所属协会有本地化阈值,只改这一个类即可。
