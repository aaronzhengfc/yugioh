//
//  UIVerticalAlignLabel.swift
//  swifttips
//
//  Created by Aaron on 25/7/2016.
//  Copyright © 2016 sightcorner. All rights reserved.
//

import Foundation
import UIKit
import SwiftyJSON

import SQLite


public var Timestamp: String {
    return "\(NSDate().timeIntervalSince1970 * 1000)"
}

public class UIVerticalAlignLabel: UILabel {
    
    enum VerticalAligment: Int {
        case VerticalAligmentTop = 0
        case VerticalAligmentMiddle = 1
        case VerticalAligmentBottom = 2
    }
    
    
    var verticalAligment: VerticalAligment = .VerticalAligmentTop {
        didSet {
            setNeedsDisplay()
        }
    }
    
    /**
     顶部和左对齐的标签
     
     - parameter bounds:
     - parameter numberOfLines:
     
     - returns:
     */
    public override func textRect(forBounds bounds: CGRect, limitedToNumberOfLines numberOfLines: Int) -> CGRect {
        let rect = super.textRect(forBounds: bounds, limitedToNumberOfLines: numberOfLines)
        
        switch verticalAligment {
        case .VerticalAligmentTop:
            return CGRect.init(x: bounds.origin.x, y: bounds.origin.y, width: rect.size.width, height: rect.size.height)
        case .VerticalAligmentMiddle:
            return CGRect.init(x: bounds.origin.x, y: bounds.origin.y + (bounds.size.height - rect.size.height) / 2, width: rect.size.width, height: rect.size.height)
        case .VerticalAligmentBottom:
            return CGRect.init(x: bounds.origin.x, y: bounds.origin.y + (bounds.size.height - rect.size.height), width: rect.size.width, height: rect.size.height)
        }
    }
    
    public override func drawText(in rect: CGRect) {
        let r = self.textRect(forBounds: rect, limitedToNumberOfLines: self.numberOfLines)
        super.drawText(in: r)
    }
}

//预计算文字高度
func preCalculateTextHeight(text: String, font: UIFont, width: CGFloat) -> CGFloat {
    let label:UILabel = UILabel(frame: CGRect.init(x: 0, y: 0, width: width, height: CGFloat.greatestFiniteMagnitude))
    label.numberOfLines = 0
    label.lineBreakMode = .byWordWrapping
    label.font = font
    label.text = text
    label.translatesAutoresizingMaskIntoConstraints = false
//    label.heightAnchor.constraint(equalToConstant: <#T##CGFloat#>).isActive = true
    label.sizeToFit()
    
    return label.frame.height
}

//获取图片链接
func getCardUrl(id: String) -> String {
    return qiniuUrlPrefix + id + qiniuUrlSuffix
}


fileprivate var cardEntitys: Array<CardEntity> = [];

private let cardColumns = "id,enName,cnName,enDesc,cnDesc,race,type,attribute,cardImages,cardSets,atk,def,level,scale,linkval,startDate,ocgReleaseDate,tcgReleaseDate"

//获取所有卡牌列表
func getCardEntity() -> Array<CardEntity> {
    if cardEntitys.count > 0 {
        if language == preLanuage {
            return cardEntitys;
        }
    }
    
    if keyValueMap.count <= 0 {
        do {
            for each in try getDB().prepare("select key, subKey, cnValue from newmap ") {
                keyValueMap.append(buildKeyValueMap(element: each))
            }
        } catch {
            print(error.localizedDescription)
        }
    }
    
    do {
        cardEntitys = []
        for each in try getDB().prepare("SELECT \(cardColumns) FROM newpro ORDER BY startDate DESC, id DESC") {
            cardEntitys.append(buildCardEntity(element: each))
        }
        preLanuage = language
    } catch {
        print(error.localizedDescription)
    }
    
    return cardEntitys
}


var language: String {
    get { return AppLanguage.current.rawValue }
    set {
        guard let selected = AppLanguage(rawValue: newValue) else { return }
        AppLanguage.current = selected
        UserDefaults.standard.set(newValue, forKey: AppLanguage.preferenceKey)
        deckViewEntitysConstant = []
    }
}
var preLanuage: String = "cn"
var keyValueMap: Array<KeyValueEntryEntity> = [];

//获取卡牌详情
func getCardEntity(id: String) -> CardEntity {
    do {
        for each in try getDB().prepare("SELECT \(cardColumns) FROM newpro WHERE id = ?", id) {
            return buildCardEntity(element: each)
        }
    } catch {
        print(error.localizedDescription)
    }
    return CardEntity()
}

private var deckViewEntitysConstant: [DeckViewEntity] = [];
func getDeckViewEntity() -> [DeckViewEntity] {
    if(deckViewEntitysConstant.count > 0) {
        return deckViewEntitysConstant
    }
    
    let tmp: [DeckViewEntity] = [
        DeckViewEntity(id: "1", title: L10n.text("我的收藏", "Favorites"), introduction: "", type: "star"),
        DeckViewEntity(id: "0", title: L10n.text("我的卡组", "My Deck"), introduction: "", type: "self")
    ]
    deckViewEntitysConstant = tmp
    return deckViewEntitysConstant
}


//设置图片
func setImage(card: UIImageView, id: String, completionHandler: ((Result) -> Void)? = nil) {
    
    let url = getCardUrl(id: id)
    
    card.kf.setImage(with: URL(string: url),
                          placeholder: UIImage(named: "defaultimg"),
                          options: [
                            .scaleFactor(UIScreen.main.scale),
                            .transition(.fade(0.1)),
                            .cacheOriginalImage]
    )
}

func buildKeyValueMap(element: [Binding?]) -> KeyValueEntryEntity {
    let keyValueEntryEntity = KeyValueEntryEntity()
    keyValueEntryEntity.key = String(element[0] as? String ?? "")
    keyValueEntryEntity.subKey = String(element[1] as? String ?? "")
    keyValueEntryEntity.cnValue = String(element[2] as? String ?? "")
    return keyValueEntryEntity;
}

//构建卡片结构
func buildCardEntity(element: [Binding?]) -> CardEntity {
    let cardEntity = CardEntity()
    //password
    cardEntity.id = String(element[0] as! Int64)
    cardEntity.enName = String(element[1] as? String ?? "")
    cardEntity.cnName = String(element[2] as? String ?? "")
    cardEntity.enDesc = String(element[3] as? String ?? "")
    cardEntity.cnDesc = String(element[4] as? String ?? "")
    cardEntity.race = String(element[5] as? String ?? "")
    cardEntity.type = String(element[6] as? String ?? "")
    cardEntity.attribute = String(element[7] as? String ?? "")
    cardEntity.cardImages = String(element[8] as? String ?? "")
    cardEntity.cardSets = String(element[9] as? String ?? "")
    cardEntity.atk = String(element[10] as? String ?? "")
    cardEntity.def = String(element[11] as? String ?? "")
    cardEntity.level = String(element[12] as? String ?? "")
    cardEntity.scale = String(element[13] as? String ?? "")
    cardEntity.linkval = String(element[14] as? String ?? "")
    cardEntity.startDate = String(element[15] as? String ?? "")
    cardEntity.ocgReleaseDate = element[16] as? String
    cardEntity.tcgReleaseDate = element[17] as? String
    //
    return cardEntity
}

func getPack(s : String?) -> String {
    if let tmp = s?.data(using: .utf8, allowLossyConversion: false) {
        do {
            let json = try JSON(data: tmp)
            var cardSet = ""
            for(_, subJson):(String, JSON) in json {
                if(cardSet != "") {
                    cardSet += ","
                }
                cardSet = "\(cardSet)\(subJson["set_code"])"
            }
            return cardSet
        } catch {
            print("ERROR \(error)")
        }
    }
    
    return ""
}


//获取分享时候使用的小图
func getShareViewImage(v: UIView) -> UIImage {
    let w = v.frame.width
    let h = v.frame.height
    let size = CGSize(width: w, height: h)
    UIGraphicsBeginImageContextWithOptions(size, false, 0)
    v.layer.render(in: UIGraphicsGetCurrentContext()!)
    let image: UIImage = UIGraphicsGetImageFromCurrentImageContext()!
    UIGraphicsEndImageContext()
    
    return image
}

//判断当前是否iphonex，做特殊处理
func isIPhoneX() -> Bool {
    if UIDevice().userInterfaceIdiom == .phone {
        if UIScreen.main.nativeBounds.height >= 1792 {
            return true
        }
//        switch UIScreen.main.nativeBounds.height {
//        case 2436:
//            return true
//        case 2688:
//            return true
//        case 1792:
//            return true
//        default:
//            return false
//        }
    }
    return false
}



func getValue(entry: KeyValueEntryEntity) -> String {
    return language == "cn" && !entry.cnValue.isEmpty ? entry.cnValue : entry.subKey
}

func getValue(key: String, subKey: String, language: String) -> String {
    guard language == "cn" else { return subKey }
    return keyValueMap.first { $0.key == key && $0.subKey == subKey }
        .map { $0.cnValue.isEmpty ? subKey : $0.cnValue } ?? subKey
}

func getValues(inputKey: String) -> Array<String> {
    var values: Array<String>! = []
    for entry in keyValueMap {
        if entry.key == inputKey {
            let value = getValue(entry: entry)
            values.append(value)
        }
    }
    
    return values;
}
