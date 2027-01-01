// 扩展 CoreTestConstants 收口超大尺寸档位、满画布布局求解、持久化钳位与美学豁免测试常量。
import Foundation

/// 扩展核心领域测试常量以覆盖 XL 档位、突破覆盖率预算、自定义大尺寸落盘与大尺幅美学豁免场景。
extension CoreTestConstants {
    static let xlRawValue: String = "XL" // 超大语义尺寸档位序列化字符串原始值
    static let xlExpectedWidth: Int = 6 // XL 语义尺寸档位预期默认列宽
    static let xlExpectedHeight: Int = 4 // XL 语义尺寸档位预期默认行高
    static let areaBoundarySmallMinW: Int = 1 // 面积下界一格验证宽度
    static let areaBoundarySmallMinH: Int = 1 // 面积下界一格验证高度
    static let areaBoundarySmallMaxW: Int = 2 // S 档四格面积上限验证宽度
    static let areaBoundarySmallMaxH: Int = 2 // S 档四格面积上限验证高度
    static let areaBoundaryMediumMinW: Int = 5 // M 档五格面积下限验证宽度
    static let areaBoundaryMediumMinH: Int = 1 // M 档五格面积下限验证高度
    static let areaBoundaryMediumMaxW: Int = 4 // M 档八格面积上限验证宽度
    static let areaBoundaryMediumMaxH: Int = 2 // M 档八格面积上限验证高度
    static let areaBoundaryLargeMinW: Int = 3 // L 档九格面积下限验证宽度
    static let areaBoundaryLargeMinH: Int = 3 // L 档九格面积下限验证高度
    static let areaBoundaryLargeMaxW: Int = 4 // L 档十六格面积上限验证宽度
    static let areaBoundaryLargeMaxH: Int = 4 // L 档十六格面积上限验证高度
    static let areaBoundaryXLMinW: Int = 17 // XL 档十七格面积下限验证宽度
    static let areaBoundaryXLMinH: Int = 1 // XL 档十七格面积下限验证高度
    static let largeCustomW: Int = 8 // 自定义大型组件测试列宽
    static let largeCustomH: Int = 6 // 自定义大型组件测试行高
    static let fullCanvasW: Int = 12 // 满画布大型组件测试列宽
    static let fullCanvasH: Int = 8 // 满画布大型组件测试行高
    static let overflowClampW: Int = 20 // 超画布越界钳位测试原始列宽
    static let overflowClampH: Int = 15 // 超画布越界钳位测试原始行高
    static let centeredLargeX: Int = 2 // 十二列画布居中八列组件的起始列索引
    static let centeredLargeY: Int = 1 // 居中八乘五组件的起始行索引
    static let centeredLargeH: Int = 5 // 居中八乘五组件的行高
    static let centeredXLX: Int = 3 // 十二列画布居中六列 XL 组件的起始列索引
    static let centeredXLY: Int = 2 // 居中六乘四 XL 组件的起始行索引
    static let widescreenH: Int = 2 // 宽屏十二乘二组件的行高
    static let portraitTallW: Int = 2 // 竖屏二乘八组件的列宽
    static let peerNonAlignedX: Int = 0 // 居中齐平测试中不与居中组件共线的辅助组件起始列
    static let peerNonAlignedY: Int = 6 // 居中齐平测试中不与居中组件共线的辅助组件起始行
    static let largeWidgetIdRequested: String = "w-large-requested" // 新请求大型组件测试标识
    static let largeWidgetIdFullCanvas: String = "w-large-full-canvas" // 满画布大型组件测试标识
    static let largeWidgetIdUserPrompt: String = "w-large-user-prompt" // 用户创建大型组件测试标识
    static let largeWidgetIdAutoOverflow: String = "w-large-auto-overflow" // 后台自动超预算组件测试标识
    static let largeWidgetIdStoreCustom: String = "w-store-custom-8x6" // 持久化自定义八乘六组件测试标识
    static let largeWidgetIdStoreFull: String = "w-store-full-12x8" // 持久化满画布组件测试标识
    static let largeWidgetIdStoreClamp: String = "w-store-clamp-20x15" // 持久化超界钳位组件测试标识
    static let largeWidgetIdAestheticXL: String = "w-aesthetic-xl-6x4" // 美学评估居中六乘四组件测试标识
    static let largeWidgetIdAestheticCenter8x5: String = "w-aesthetic-center-8x5" // 美学评估居中八乘五组件测试标识
    static let largeWidgetIdAestheticWide: String = "w-aesthetic-wide-12x2" // 美学评估宽屏十二乘二组件测试标识
    static let largeWidgetIdAestheticTall: String = "w-aesthetic-tall-2x8" // 美学评估竖屏二乘八组件测试标识
    static let largeWidgetIdAestheticFull: String = "w-aesthetic-full-12x8" // 美学评估满画布十二乘八组件测试标识
    static let largeWidgetIdPeerAnchor: String = "w-aesthetic-peer-corner" // 美学评估非共线对照组件标识
    static let symmetricWideX: Int = 1 // 十二列画布对称居中十乘六组件的起始列索引
    static let symmetricWideY: Int = 1 // 八行画布对称居中十乘六组件的起始行索引
    static let symmetricWideW: Int = 10 // 对称居中十乘六组件的列宽
    static let symmetricWideH: Int = 6 // 对称居中十乘六组件的行高
    static let oddCenteredX: Int = 3 // 十二列画布奇宽居中五乘四组件的起始列索引
    static let oddCenteredY: Int = 2 // 奇宽居中五乘四组件的起始行索引
    static let oddCenteredW: Int = 5 // 奇宽居中五乘四组件的列宽
    static let oddCenteredH: Int = 4 // 奇宽居中五乘四组件的行高
    static let largeWidgetIdWholeUser8x6: String = "w-whole-user-8x6" // 整桌评估用户大型八乘六组件测试标识
    static let largeWidgetIdWholeUser10x6: String = "w-whole-user-10x6" // 整桌评估用户对称十乘六组件测试标识
    static let largeWidgetIdWholeUser12x2: String = "w-whole-user-12x2" // 整桌评估用户宽屏十二乘二组件测试标识
    static let largeWidgetIdWholeAutoLarge: String = "w-whole-auto-8x6" // 整桌评估自动大尺寸中心入侵组件测试标识
    static let largeWidgetIdFocusedOdd5x4: String = "w-focused-odd-5x4" // 聚焦评估奇宽居中五乘四组件测试标识
    static let largeWidgetIdFocusedSym10x6: String = "w-focused-sym-10x6" // 聚焦评估对称居中十乘六组件测试标识
    static let largeWidgetPriority: Double = 0.92 // 大型组件布局测试高优先级分值
    static let largeWidgetTitle: String = "大型组件" // 大型组件测试默认标题
}
