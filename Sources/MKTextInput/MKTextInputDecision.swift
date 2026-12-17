import Foundation

/// 一次文本编辑的处理结果。此类型不依赖 UIKit，也不主动修改控件。
public nonisolated enum MKTextInputDecision: Equatable {
    /// 保留原生编辑行为；对于 `normalize`，表示文本和选区无需修改。
    case allow
    /// 拒绝本次变化，由控件适配器保留或恢复上一次有效文本。
    case reject(Reason)
    /// 使用修正后的完整文本和 UTF-16 选区，适配器应同时更新文本、选区并通知变化。
    case replace(text: String, selection: NSRange)

    /// 写回指令包含具体的 UTF-16 内容，不能将编码不同的规范等价文本视为同一指令。
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.allow, .allow):
            return true
        case let (.reject(lhsReason), .reject(rhsReason)):
            return lhsReason == rhsReason
        case let (.replace(lhsText, lhsSelection), .replace(rhsText, rhsSelection)):
            return lhsSelection == rhsSelection && lhsText.utf16.elementsEqual(rhsText.utf16)
        default:
            return false
        }
    }

    /// 机器可读的拒绝原因，不包含业务提示文案。
    public enum Reason: Equatable {
        /// 选区越界、溢出或拆开 UTF-16 代理对。
        case invalidRange
        /// 长度为负数、小数位为负数或分隔符配置无效。
        case invalidConfiguration
        case invalidCharacters
        case invalidNumber
        case lengthExceeded
        case leadingWhitespace
        case trailingWhitespace
        case lineBreak
        case customValidation
    }
}
