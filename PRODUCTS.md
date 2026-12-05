# 商品表 / Product table

运行中的文件：`~/Library/Application Support/PaycheckQuest/products.csv`。
本目录的 products.csv 是默认样例；修改它不会改变已安装的用户数据。
从菜单栏美元圆圈 → Reveal Products CSV 定位运行中的文件。
编辑后选择 Reload Products，成功后立即重算里程碑。

| 列 | 规则 |
|---|---|
| id | 必填、唯一、稳定的标识，例如 coffee |
| name | 显示名称，1–80 个字符；建议简短，较长名称截断显示 |
| price_cny | 正数人民币（兼容旧表头 price_usd），最多两位小数，最大 1000000；允许同价商品，按 CSV 原始顺序稳定排序，同价组会同时解锁 |
| emoji | 自定义商品备用图标；空白时显示 ✨ |
| icon | 透明贴纸：mixue、bilibili、bbq、labubu、lefit、babymonster、uniqlo、duolingo、anker、stanley、weeknd、gta6、jacquemus、miami；保留旧涂鸦键，未知或空白时使用 emoji |

使用 UTF-8，保留表头和列顺序。按价格自动排序，不按文件顺序推进。
价格是今日收入里程碑，不是累计购买金额。解锁不扣钱。
有逗号的名称用双引号括起；名称内的双引号写成两个双引号：

```csv
id,name,price_cny,emoji,icon
tea,"Tea, extra ice",4.50,🧋,
book,"The ""good"" book",25.00,📚,
```

解析失败会显示行号并保留上次有效数据；重启也会使用 products.last-good.csv 缓存。
不会自动覆盖错误文件。修复后重新加载即可。CSV 中不要插入注释行。

当前默认表为 14 件商品（含蜜雪冰城柠檬水、哔哩哔哩大会员、烤肉自助、乐刻健身月卡、优衣库摇粒绒外套等，以人民币计价）。Anker 与 Stanley 均为 ¥333.17，组成同一里程碑：组件叠放两张贴纸并同时解锁，不扣钱也不重复计价。
