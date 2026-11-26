import UIKit
import Kingfisher
import Agrume

class CardDetailViewController: UIViewController {
    var cardEntity: CardEntity!
    var proxy: UIScrollView!

    private let accent = UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.42, green: 0.78, blue: 0.65, alpha: 1)
        : UIColor(red: 0.12, green: 0.36, blue: 0.29, alpha: 1) }
    private let pageBackground = UIColor { $0.userInterfaceStyle == .dark
        ? .systemBackground : UIColor(red: 0.96, green: 0.965, blue: 0.96, alpha: 1) }

    private let cardService = CardService()
    private let scrollView = UIScrollView()
    private let content = UIStackView()
    private let cardImage = UIImageView()
    private let favoriteButton = UIButton(type: .system)

    private var priceHistory: CardmarketPriceHistory?
    private var historyDays = 7
    private var historyMetric = "average"
    private let historyPeriodButton = UIButton(type: .system)
    private let historyMetricButton = UIButton(type: .system)
    private let historyContent = UIStackView()

    override func loadView() {
        view = UIView()
        view.backgroundColor = pageBackground
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L10n.text("卡牌详情", "Card Details")
        view.tintColor = accent
        navigationItem.rightBarButtonItem = WeChatSharing.shareButton(target: self, action: #selector(shareButtonHandler))
        setupLayout()
        populateContent()
        updateFavorite()
    }

    private func label(_ text: String, style: UIFont.TextStyle, color: UIColor = .label) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    private func setupLayout() {
        scrollView.alwaysBounceVertical = true
        content.axis = .vertical
        content.spacing = 10
        content.isLayoutMarginsRelativeArrangement = true
        content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 12, trailing: 16)
        content.backgroundColor = pageBackground
        view.addSubview(scrollView)
        scrollView.addSubview(content)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
        favoriteButton.addTarget(self, action: #selector(toggleFavorite), for: .touchUpInside)
    }

    private func populateContent() {
        cardImage.translatesAutoresizingMaskIntoConstraints = false
        cardImage.contentMode = .scaleAspectFit
        cardImage.isUserInteractionEnabled = true
        cardImage.accessibilityLabel = L10n.text("查看卡牌大图", "View full card image")
        cardImage.accessibilityTraits = .button
        cardImage.isAccessibilityElement = true
        cardImage.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(showCardImage)))
        let preferredArtworkWidth = cardImage.widthAnchor.constraint(equalToConstant: 104)
        preferredArtworkWidth.priority = UILayoutPriority(998)
        NSLayoutConstraint.activate([
            preferredArtworkWidth,
            cardImage.widthAnchor.constraint(lessThanOrEqualToConstant: 104),
            cardImage.widthAnchor.constraint(greaterThanOrEqualToConstant: 64),
            cardImage.heightAnchor.constraint(equalTo: cardImage.widthAnchor, multiplier: 230 / 160)
        ])
        cardImage.kf.setImage(with: URL(string: getCardUrl(id: cardEntity.id)), placeholder: UIImage(named: "defaultimg"))
        let summary = UIStackView()
        summary.axis = .vertical
        summary.spacing = 8
        let name = label(cardEntity.getName() ?? "", style: .headline)
        favoriteButton.accessibilityIdentifier = "detailFavoriteStar"
        favoriteButton.setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(font: name.font, scale: .small), forImageIn: .normal)
        NSLayoutConstraint.activate([
            favoriteButton.widthAnchor.constraint(equalToConstant: 44),
            favoriteButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        let titleRow = UIStackView(arrangedSubviews: [name, favoriteButton])
        titleRow.alignment = .center
        titleRow.spacing = 4
        summary.addArrangedSubview(titleRow)
        let metadata = cardEntity.getMetadataText()
        summary.addArrangedSubview(label(metadata, style: .footnote, color: .secondaryLabel))

        let stats = cardEntity.getStatsText()
        if !stats.isEmpty {
            let values = label(stats, style: .footnote, color: .secondaryLabel)
            values.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .monospacedDigitSystemFont(ofSize: 13, weight: .regular))
            summary.addArrangedSubview(values)
        }
        let metadataRow = CardMetadataRow()
        metadataRow.configure(cardID: cardEntity.id, date: cardEntity.getStartDate())
        summary.addArrangedSubview(UIView())
        summary.addArrangedSubview(metadataRow)

        // Let the artwork yield some width on smaller phones before scrolling the metadata.
        let visibleMetadata = summary.widthAnchor.constraint(greaterThanOrEqualTo: metadataRow.contentLayoutGuide.widthAnchor)
        visibleMetadata.priority = UILayoutPriority(999)
        visibleMetadata.isActive = true
        let artworkSummary = UIStackView(arrangedSubviews: [cardImage, summary])
        artworkSummary.spacing = 10
        artworkSummary.alignment = .center
        summary.heightAnchor.constraint(greaterThanOrEqualTo: cardImage.heightAnchor).isActive = true
        let header = makePanel([artworkSummary])
        header.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        content.addArrangedSubview(header)
        addPanel(title: L10n.text("卡牌效果", "Card Effect"), body: cardEntity.getDesc() ?? "")
        addArchivedRestrictionPanel()
        addPricePanel()
        addAlternateImages()
        addPrintingsPanel()
    }

    private func addPrintingsPanel() {
        var views: [UIView] = [panelHeading(L10n.text("收录版本", "Printings"))]
        let data = (cardEntity.cardSets ?? "").data(using: .utf8)
        let sets = data.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [[String: Any]] } ?? []
        let printings = sets.map { set -> CardPrinting in
            func value(_ key: String) -> String {
                guard let text = set[key] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return L10n.text("未知", "Unknown")
                }
                return text
            }
            return CardPrinting(name: value("set_name"), code: value("set_code"), rarity: localizedRarity(value("set_rarity")))
        }
        let previewLimit = 3
        if printings.isEmpty {
            views.append(label(L10n.text("暂无收录版本信息", "No printing information available"), style: .subheadline, color: .secondaryLabel))
        }
        for printing in printings.prefix(previewLimit) {
            let name = label(printing.name, style: .subheadline)
            let details = label(printing.details, style: .footnote, color: .secondaryLabel)
            let row = UIStackView(arrangedSubviews: [name, details])
            row.axis = .vertical
            row.spacing = 2
            views.append(row)
        }
        if printings.count > previewLimit {
            var configuration = UIButton.Configuration.plain()
            configuration.title = L10n.text("查看全部 \(printings.count) 个版本", "View all \(printings.count) printings")
            configuration.image = UIImage(systemName: "chevron.forward")
            configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .footnote)
            configuration.imagePlacement = .trailing
            configuration.imagePadding = 6
            configuration.contentInsets = .zero
            let button = UIButton(configuration: configuration)
            button.addAction(UIAction { [weak self] _ in
                let list = CardPrintingsViewController(printings: printings)
                self?.navigationController?.pushViewController(list, animated: true)
            }, for: .touchUpInside)
            button.contentHorizontalAlignment = .leading
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.accessibilityIdentifier = "viewAllCardPrintings"
            views.append(button)
        }
        let panel = makePanel(views)
        panel.accessibilityIdentifier = "cardPrintingsPanel"
        content.addArrangedSubview(panel)
    }

    private func localizedRarity(_ rarity: String) -> String {
        guard AppLanguage.current == .simplifiedChinese else { return rarity }
        let names: [String: String] = [
            "common": "平卡", "rare": "银字", "super rare": "面闪",
            "ultra rare": "金闪", "secret rare": "银碎", "ultimate rare": "立体",
            "ghost rare": "幽灵稀有", "gold rare": "黄金闪", "gold secret rare": "黄金碎",
            "ghost/gold rare": "幽灵黄金稀有", "collector's rare": "收藏家稀有",
            "extra secret rare": "额外银碎", "prismatic secret rare": "棱镜银碎",
            "quarter century secret rare": "25周年银碎", "starlight rare": "星光稀有",
            "platinum rare": "白金稀有", "platinum secret rare": "白金银碎",
            "premium gold rare": "高级黄金稀有", "ultra secret rare": "金字银碎",
            "normal parallel rare": "平卡平行稀有", "super parallel rare": "面闪平行稀有",
            "ultra parallel rare": "金闪平行稀有", "mosaic rare": "马赛克稀有",
            "shatterfoil rare": "碎片闪稀有", "starfoil": "星闪", "starfoil rare": "星闪稀有",
            "short print": "短印", "super short print": "超短印",
            "10000 secret rare": "万物创世龙银碎", "grand master rare": "大师稀有",
            "ultra rare (pharaoh's rare)": "金闪（法老稀有）",
            "duel terminal normal parallel rare": "决斗终端平卡平行稀有",
            "duel terminal normal rare parallel rare": "决斗终端平卡稀有平行稀有",
            "duel terminal rare parallel rare": "决斗终端银字平行稀有",
            "duel terminal super parallel rare": "决斗终端面闪平行稀有",
            "duel terminal ultra parallel rare": "决斗终端金闪平行稀有"
        ]
        guard let name = names[rarity.lowercased()] else { return rarity }
        return "\(name)（\(rarity)）"
    }

    private func addPricePanel() {
        let heading = panelHeading(L10n.text("卡牌参考价格", "Card Reference Prices"))
        var views: [UIView] = [heading]
        if let summary = PhysicalCardService.marketSummary(id: cardEntity.id ?? "") {
            func priceRow(_ title: String, _ price: Decimal, _ identifier: String) -> UIView {
                let name = label(title, style: .subheadline, color: .secondaryLabel)
                let value = label(L10n.euro(price), style: .headline, color: accent)
                value.font = UIFont.preferredFont(forTextStyle: .headline).withTraits(.traitBold)
                value.textAlignment = .right
                value.accessibilityIdentifier = identifier
                let row = UIStackView(arrangedSubviews: [name, value])
                row.axis = .horizontal
                row.spacing = 12
                row.alignment = .firstBaseline
                return row
            }
            views.append(priceRow(L10n.text("最低价格", "Lowest price"), summary.minimum, "cardmarketMinimum"))
            views.append(priceRow(L10n.text("最高价格", "Highest price"), summary.maximum, "cardmarketMaximum"))
            views.append(priceRow(L10n.text("平均价格", "Average price"), summary.average, "cardmarketAverage"))
            let dateFormatter = DateFormatter()
            dateFormatter.dateStyle = .medium
            dateFormatter.timeStyle = .short
            views.append(label(L10n.text("Cardmarket · 价格快照：\(dateFormatter.string(from: summary.snapshotDate))", "Cardmarket · Price snapshot: \(dateFormatter.string(from: summary.snapshotDate))"), style: .caption1, color: .secondaryLabel))
            views.append(label(L10n.text("基于 \(summary.productCount) 个商品的有效最低挂牌价；平均值按商品等权计算。不同版本、语言和品相价格可能不同。", "Based on valid lowest listings for \(summary.productCount) products; the average weights each product equally. Prices vary by printing, language and condition."), style: .caption1, color: .secondaryLabel))
        } else {
            views.append(label(L10n.text("暂无可用价格", "No price available"), style: .subheadline, color: .secondaryLabel))
        }
        let panel = makePanel(views)
        panel.accessibilityIdentifier = "cardPricePanel"
        content.addArrangedSubview(panel)
    }

    private func addPriceHistoryPanel() {
        historyContent.axis = .vertical
        historyContent.spacing = 8
        historyContent.addArrangedSubview(label(L10n.text("暂无价格历史", "Price history unavailable"), style: .caption1, color: .secondaryLabel))
        let selectors = UIStackView(arrangedSubviews: [historyPeriodButton, historyMetricButton])
        selectors.axis = .horizontal
        selectors.distribution = .fillEqually
        selectors.spacing = 8
        historyPeriodButton.showsMenuAsPrimaryAction = true
        historyMetricButton.showsMenuAsPrimaryAction = true
        let panel = makePanel([panelHeading(L10n.text("价格走势", "Price history")), selectors, historyContent])
        panel.accessibilityIdentifier = "cardmarketHistoryPanel"
        content.addArrangedSubview(panel)
        updateHistoryMenus()
        loadPriceHistory()
    }

    private func updateHistoryMenus() {
        historyPeriodButton.setTitle(L10n.text("近 \(historyDays) 天 ▾", "Last \(historyDays) days ▾"), for: .normal)
        historyPeriodButton.menu = UIMenu(children: [7, 30, 90].map { days in
            UIAction(title: L10n.text("近 \(days) 天", "Last \(days) days"), state: days == historyDays ? .on : .off) { [weak self] _ in
                self?.historyDays = days
                self?.updateHistoryMenus()
                self?.renderPriceHistory()
            }
        })
        let metrics = [("minimum", "最低价", "Minimum"), ("maximum", "最高价", "Maximum"), ("average", "平均价", "Average")]
        let selected = metrics.first { $0.0 == historyMetric } ?? metrics[2]
        historyMetricButton.setTitle(L10n.text(selected.1, selected.2) + " ▾", for: .normal)
        historyMetricButton.menu = UIMenu(children: metrics.map { metric in
            UIAction(title: L10n.text(metric.1, metric.2), state: metric.0 == historyMetric ? .on : .off) { [weak self] _ in
                self?.historyMetric = metric.0
                self?.updateHistoryMenus()
                self?.renderPriceHistory()
            }
        })
    }

    private func loadPriceHistory() {
        guard let id = cardEntity.id, !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }),
              let base = Bundle.main.object(forInfoDictionaryKey: "CardmarketHistoryBaseURL") as? String,
              let url = URL(string: base), url.scheme?.lowercased() == "https", url.host != nil else { return }
        for view in historyContent.arrangedSubviews { historyContent.removeArrangedSubview(view); view.removeFromSuperview() }
        historyContent.addArrangedSubview(label(L10n.text("正在加载价格历史…", "Loading price history…"), style: .caption1, color: .secondaryLabel))
        let fileURL = url.appendingPathComponent("cards").appendingPathComponent(id + ".json")
        var request = URLRequest(url: fileURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            let value = data.flatMap { try? JSONDecoder().decode(CardmarketPriceHistory.self, from: $0) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let response = response as? HTTPURLResponse, response.statusCode == 200,
                      let history = value, history.schemaVersion == 4, history.cardId == id,
                      history.currency == "EUR", history.metric == "product_low_summary" else {
                    (self.historyContent.arrangedSubviews.first as? UILabel)?.text = L10n.text("价格历史暂时无法加载", "Unable to load price history")
                    return
                }
                self.priceHistory = history
                self.renderPriceHistory()
            }
        }.resume()
    }

    private func renderPriceHistory() {
        for view in historyContent.arrangedSubviews { historyContent.removeArrangedSubview(view); view.removeFromSuperview() }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)!
        formatter.dateFormat = "yyyy-MM-dd"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = formatter.timeZone
        let today = calendar.startOfDay(for: Date())
        let earliest = calendar.date(byAdding: .day, value: -(historyDays - 1), to: today) ?? today
        let records = (priceHistory?.history ?? []).compactMap { day -> (Date, CardmarketPriceHistory.Entry)? in
            guard let date = formatter.date(from: day.date), formatter.string(from: date) == day.date, date >= earliest, date <= today else { return nil }
            return (date, day)
        }.sorted { $0.0 < $1.0 }
        let points = records.compactMap { date, summary -> CardmarketHistoryChart.Point? in
            let price = historyMetric == "minimum" ? summary.minimum : historyMetric == "maximum" ? summary.maximum : summary.average
            guard price.isFinite, price > 0 else { return nil }
            return .init(date: date, price: price)
        }
        guard let latest = records.last, let point = points.last else {
            historyContent.addArrangedSubview(label(L10n.text("该时段暂无可用价格历史", "No price history available for this period"), style: .caption1, color: .secondaryLabel))
            return
        }
        let date = formatter.string(from: latest.0)
        let value = String(format: "%.2f", point.price)
        let count = latest.1.productCount
        historyContent.addArrangedSubview(label(L10n.text("最近记录：\(date) · €\(value) · \(count) 个商品", "Latest: \(date) · €\(value) · \(count) products"), style: .caption1, color: .secondaryLabel))
        if points.count >= 2 {
            let chart = CardmarketHistoryChart(points: points)
            chart.heightAnchor.constraint(equalToConstant: 130).isActive = true
            historyContent.addArrangedSubview(chart)
            historyContent.addArrangedSubview(label("\(formatter.string(from: points[0].date)) — \(date)", style: .caption2, color: .secondaryLabel))
        } else {
            historyContent.addArrangedSubview(label(L10n.text("积累至少两天的数据后显示走势图。", "The chart appears once two days of data are available."), style: .caption1, color: .secondaryLabel))
        }
        historyContent.addArrangedSubview(label(L10n.text("基于各商品有效最低挂牌价，平均值按商品等权计算；缺失日期不连接。", "Based on each product's valid lowest listing, equally weighted; missing dates are not connected."), style: .caption1, color: .secondaryLabel))
    }

    private func addArchivedRestrictionPanel() {
        let service = BanlistService.shared
        let heading = panelHeading(L10n.text("历史禁限表", "Forbidden & Limited History"))
        heading.accessibilityIdentifier = "banlistHistory"
        var views: [UIView] = [heading]

        for format in CardFormat.allCases {
            let formatHeading = label(format.rawValue, style: .subheadline)
            formatHeading.font = UIFont.preferredFont(forTextStyle: .subheadline).withTraits(.traitBold)
            formatHeading.accessibilityIdentifier = "banlistHistory" + format.rawValue
            views.append(formatHeading)
            let history = service.history(for: cardEntity.id, format: format)
            if history.isEmpty {
                views.append(label(L10n.text("已收录版本中没有限制变化", "No restriction changes in the archive"), style: .caption1, color: .secondaryLabel))
            } else {
                for entry in history {
                    let status = entry.restriction?.title ?? L10n.text("待更新", "Unknown")
                    let upcoming = entry.release.effectiveDate > BanlistService.today
                        ? L10n.text(" · 尚未生效", " · Upcoming") : ""
                    let incomplete = !entry.release.isComplete
                        ? L10n.text(" · 资料不完整", " · Incomplete archive") : ""
                    let row = label("\(entry.release.effectiveDate) · \(status)\(upcoming)\(incomplete)",
                                    style: .caption1, color: RestrictionBadgeLabel.ink(for: entry.restriction))
                    views.append(row)
                }
            }
        }
        let panel = makePanel(views)
        panel.accessibilityIdentifier = "banlistHistoryPanel"
        content.addArrangedSubview(panel)
    }

    private func panelHeading(_ title: String) -> UILabel {
        let heading = label(title, style: .footnote, color: accent)
        heading.font = UIFont.preferredFont(forTextStyle: .footnote).withTraits(.traitBold)
        return heading
    }

    private func addPanel(title: String, body: String) {
        let text = label(body, style: .subheadline)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        text.attributedText = NSAttributedString(string: body, attributes: [.paragraphStyle: paragraph])
        content.addArrangedSubview(makePanel([panelHeading(title), text]))
    }

    private func makePanel(_ views: [UIView]) -> UIStackView {
        let panel = UIStackView(arrangedSubviews: views)
        panel.axis = .vertical
        panel.spacing = 8
        panel.isLayoutMarginsRelativeArrangement = true
        panel.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        panel.backgroundColor = .secondarySystemGroupedBackground
        panel.layer.cornerRadius = 14
        panel.layer.cornerCurve = .continuous
        return panel
    }

    private func addAlternateImages() {
        guard let data = cardEntity.getCardImages().data(using: .utf8),
              let images = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return }
        let ids = images.compactMap { ($0["id"] as? NSNumber)?.stringValue }.filter { $0 != cardEntity.id }
        guard !ids.isEmpty else { return }
        let scroller = UIScrollView()
        let row = UIStackView()
        row.spacing = 12
        scroller.addSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroller.heightAnchor.constraint(equalToConstant: 116),
            row.leadingAnchor.constraint(equalTo: scroller.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroller.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroller.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroller.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroller.frameLayoutGuide.heightAnchor)
        ])
        for id in ids {
            let image = UIImageView()
            image.contentMode = .scaleAspectFit
            image.isUserInteractionEnabled = true
            image.widthAnchor.constraint(equalToConstant: 80).isActive = true
            image.kf.setImage(with: URL(string: getCardUrl(id: id)), placeholder: UIImage(named: "defaultimg"))
            image.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(showAlternateImage(_:))))
            row.addArrangedSubview(image)
        }
        let heading = panelHeading(L10n.text("其他卡图", "Alternate Artwork"))
        content.addArrangedSubview(makePanel([heading, scroller]))
    }

    @objc private func showCardImage() { showImage(cardImage.image) }
    @objc private func showAlternateImage(_ gesture: UITapGestureRecognizer) {
        showImage((gesture.view as? UIImageView)?.image)
    }
    private func showImage(_ image: UIImage?) {
        guard let image = image else { return }
        let viewer = Agrume(image: image)
        viewer.hideStatusBar = true
        viewer.show(from: self)
    }

    @objc private func toggleFavorite() {
        if cardService.isExist(id: cardEntity.id) { cardService.delete(id: cardEntity.id) }
        else { cardService.save(id: cardEntity.id) }
        updateFavorite()
        FavoriteFeedback.play(on: favoriteButton, selected: cardEntity.isSelected)
    }

    private func updateFavorite() {
        let selected = cardService.isExist(id: cardEntity.id)
        cardEntity.isSelected = selected
        favoriteButton.setImage(UIImage(systemName: selected ? "star.fill" : "star"), for: .normal)
        favoriteButton.tintColor = selected ? .systemOrange : .tertiaryLabel
        favoriteButton.accessibilityLabel = selected ? L10n.text("取消收藏", "Remove from favorites") : L10n.text("收藏卡牌", "Favorite card")
        favoriteButton.accessibilityTraits = selected ? [.button, .selected] : [.button]
    }

    @objc private func shareButtonHandler() {
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(size: content.bounds.size, format: format).image { context in
            let previousAlpha = favoriteButton.alpha
            favoriteButton.alpha = 0
            defer { favoriteButton.alpha = previousAlpha }
            content.layer.render(in: context.cgContext)
        }
        WeChatSharing.sendImage(image, from: self)
    }
}

private struct CardPrinting {
    let name: String
    let code: String
    let rarity: String
    var details: String { "\(code) · \(rarity)" }
}

private final class CardPrintingsViewController: UITableViewController, UISearchResultsUpdating {
    private let printings: [CardPrinting]
    private var results: [CardPrinting]
    private let search = UISearchController(searchResultsController: nil)

    init(printings: [CardPrinting]) {
        self.printings = printings
        self.results = printings
        super.init(style: .insetGrouped)
        title = L10n.text("收录版本", "Printings")
        hidesBottomBarWhenPushed = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "Printing")
        tableView.allowsSelection = false
        tableView.keyboardDismissMode = .onDrag
        search.searchBar.placeholder = L10n.text("搜索卡包、编号或稀有度", "Search by set, code or rarity")
        search.searchBar.searchTextField.accessibilityIdentifier = "cardPrintingSearch"
        search.obscuresBackgroundDuringPresentation = false
        search.searchResultsUpdater = self
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
    }

    func updateSearchResults(for searchController: UISearchController) {
        let query = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        results = query.isEmpty ? printings : printings.filter {
            $0.name.localizedCaseInsensitiveContains(query) || $0.details.localizedCaseInsensitiveContains(query)
        }
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results.count
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        results.isEmpty ? L10n.text("没有匹配的版本", "No matching printings") : nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "Printing", for: indexPath)
        let printing = results[indexPath.row]
        var configuration = UIListContentConfiguration.subtitleCell()
        configuration.text = printing.name
        configuration.secondaryText = printing.details
        configuration.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = configuration
        return cell
    }
}

private extension UIFont {
    func withTraits(_ traits: UIFontDescriptor.SymbolicTraits) -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(traits) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}

private struct CardmarketPriceHistory: Decodable {
    struct Entry: Decodable { let date: String; let minimum: Double; let maximum: Double; let average: Double; let productCount: Int }
    let schemaVersion: Int
    let cardId: String
    let currency: String
    let metric: String
    let history: [Entry]
}

private final class CardmarketHistoryChart: UIView {
    struct Point { let date: Date; let price: Double }
    private let points: [Point]
    init(points: [Point]) {
        self.points = points
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityLabel = L10n.text("价格走势图，\(points.count) 条记录", "Price chart, \(points.count) records")
        backgroundColor = .clear
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func draw(_ rect: CGRect) {
        guard points.count >= 2, let context = UIGraphicsGetCurrentContext() else { return }
        let low = points.map(\.price).min() ?? 0
        let high = points.map(\.price).max() ?? 0
        let start = points[0].date.timeIntervalSince1970
        let span = max(points[points.count - 1].date.timeIntervalSince1970 - start, 1)
        let plot = rect.insetBy(dx: 6, dy: 12)
        func position(_ point: Point) -> CGPoint {
            let x = CGFloat((point.date.timeIntervalSince1970 - start) / span)
            let y = high == low ? 0.5 : CGFloat((point.price - low) / (high - low))
            return CGPoint(x: plot.minX + plot.width * x, y: plot.maxY - plot.height * y)
        }
        UIColor.systemGreen.setStroke()
        UIColor.systemGreen.setFill()
        context.setLineWidth(2)
        for index in points.indices {
            let point = position(points[index])
            if index > 0 && points[index].date.timeIntervalSince(points[index - 1].date) <= 90000 {
                context.move(to: position(points[index - 1]))
                context.addLine(to: point)
                context.strokePath()
            }
            context.fillEllipse(in: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5))
        }
        let textColor = UIColor.secondaryLabel
        let font = UIFont.preferredFont(forTextStyle: .caption2)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
        (String(format: "€%.2f", high) as NSString).draw(at: CGPoint(x: 6, y: 0), withAttributes: attributes)
        if high != low { (String(format: "€%.2f", low) as NSString).draw(at: CGPoint(x: 6, y: rect.height - font.lineHeight), withAttributes: attributes) }
    }
}
