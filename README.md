# yugioh

## 卡片数据库更新

- `docs/local-data/cards-maintenance.cdb` 是本地完整维护库，包含来源、同步记录和 Cardmarket 映射。此路径被 Git 忽略，须另外备份；它不随 App 打包。
- 数据更新脚本默认写入维护库。更新完成后，在项目根目录运行 `python3 scripts/build_app_database.py`，生成 `yugioh/cards.cdb`，然后再构建 App。没有运行生成命令时，App 仍使用上一次生成的数据。
- `yugioh/cards.cdb` 是 Git 跟踪、随 App 打包的精简副本。它省略 `newdeck_metadata`、`card_price_sync` 和 `cardmarket_card`，并把商品的卡片外键指向 `newpro`；另外省略卡片、价格和赛事表中 App 未使用的维护字段，完整字段保留在维护库。
- 打包时从 `newpro.miscInfo` 提取 OCG 和 TCG 首发日。缺失日期写为 NULL，`startDate` 取最早的已知首发日，供卡牌列表显示和排序。
- 维护库中的 `card_translation_ai` 按卡名和效果分别标记译稿。导出器会过滤仍有标记的字段，App 在对应位置显示英文原文。核实某个字段并写入正式卡表或社区卡库的中文后，应同时清除该字段的标记。
- 目前 `docs/` 下的维护脚本和维护库均不由 Git 跟踪；换电脑或重新克隆时，必须单独保存并恢复它们，才能继续执行现有数据更新流程。仅构建现有 App 时使用已跟踪的精简数据库即可。

角色卡组目录及已取得的配方保存在 `data/konami_character_decks.json`，只保留原作、GX 和 5D’s 三个系列，来自 Konami 卡片数据库上的玩家公开卡组，并非 Konami 官方预组。更新该资料后运行 `python3 scripts/import_character_decks.py --apply`，再运行 `python3 scripts/build_app_database.py`。无法取得配方及本地卡库缺卡的条目保留明确状态。

## Cardmarket 本机价格归档

`scripts/cardmarket_history.py` 将官方游戏王价格指南按源文件日期保存到 Git 忽略的 `docs/local-data/cardmarket-history.sqlite`，按商品 ID 保留最低价、趋势价、均价及闪卡对应字段。此归档与 App 分离，必须另行备份；已设置 Codex 每日定时执行采集。

```sh
# 下载并保存当前官方快照（需要联网）
python3 scripts/cardmarket_history.py --download
# 导入已有的官方 JSON 快照
python3 scripts/cardmarket_history.py --file 路径/price_guide_3.json
# 查看已保存日期
python3 scripts/cardmarket_history.py --status
```

脚本按 `createdAt` 归档，不会虚构缺失日期；重复导入相同快照无副作用，同一天如果源文件内容不同会拒绝覆盖并提示检查。每日自动采集需要电脑、Codex 和网络可用；关机或网络中断期间未采集的日期不会自动补齐，也可以手动执行下载命令。
