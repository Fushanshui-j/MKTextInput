import Foundation

/// 可复制、独立于控件的文本输入规则，配合 `MKTextInputBehavior` 使用，也可单独计算编辑结果。
///
/// ## 默认行为与配置速查
///
/// 默认不限制长度、字符或换行，也不清理空白。长度单位是 Swift Character，
/// 而选区始终是 UIKit／Foundation 的 UTF-16 NSRange。截断不拆开完整 Character。
/// 规则检查的是替换后的整段文本；键盘类型只影响键盘，不等于输入校验。
///
/// | 配置 | 默认值 | 作用 |
/// | --- | --- | --- |
/// | maximumLength | nil | nil 不限长，0 只允许空文本，负数是无效配置 |
/// | lengthMetric | .characters | 可改用 .utf16 或 .utf8 预算 |
/// | overflow | .truncateInsertion | 超长时缩短插入部分；.reject 拒绝整个操作 |
/// | content | .text | 普通文本；另有整数、小数及负数选项 |
/// | allowedCharacters | nil | 可选 Unicode scalar 白名单 |
/// | invalidCharacters | .reject | 白名单外字符整次拒绝，或 .remove 按完整字符移除 |
/// | leadingWhitespace | .allow | 前导空白允许、拒绝或立即修剪 |
/// | trailingWhitespace | .allow | 尾随空白允许、拒绝或在结束编辑时修剪 |
/// | lineBreaks | .allow | 换行允许、拒绝、移除或换成空格 |
/// | customValidation | nil | 内置规则之后的纯判断，不做控件操作 |
///
/// 下列配方是独立例子，按业务选用；不必同时组合所有限制。
/// 真正接入 UITextField／UITextView 的事件转发、Cell 回填与候选输入处理，见 Behavior 文件顶部。
///
/// ## 1. 普通文本、昵称、搜索词与多行描述
///
/// ```swift
/// let unrestricted = MKTextInputPolicy() // 不限制长度；也可显式 maximumLength: nil。
/// let emptyOnly = MKTextInputPolicy(maximumLength: 0)
/// let namePolicy = MKTextInputPolicy(maximumLength: 20, leadingWhitespace: .trim)
/// let searchPolicy = MKTextInputPolicy(
///     maximumLength: 15,
///     leadingWhitespace: .trim,
///     trailingWhitespace: .trim,
///     lineBreaks: .replaceWithSpace
/// )
/// let descriptionPolicy = MKTextInputPolicy(
///     maximumLength: 200,
///     leadingWhitespace: .trim,
///     lineBreaks: .allow
/// )
/// ```
///
/// `.characters` 按用户感知字符计数，组合音标、家庭 emoji 各计一个，不按字节或 UTF-16 个数计。
/// 空文本始终是可输入值，自定义校验不接收空文本；是否必填应留到业务提交时判断。
/// 配置合法性仍会检查，错误配置不会因为文本为空而被忽略。
///
/// ## 2. UTF-16 长度、UTF-8 字节预算与超长策略
///
/// ```swift
/// let utf16Policy = MKTextInputPolicy(maximumLength: 20, lengthMetric: .utf16)
/// let utf8Policy = MKTextInputPolicy(maximumLength: 60, lengthMetric: .utf8)
/// let rejectOverflow = MKTextInputPolicy(maximumLength: 20, overflow: .reject)
/// let truncateOverflow = MKTextInputPolicy(maximumLength: 20, overflow: .truncateInsertion)
/// ```
///
/// 只有后端或业务明确按 UTF-16／UTF-8 限制时才选择对应单位。
/// 例如 `A😀B` 是 3 个 Character、4 个 UTF-16 code unit、6 个 UTF-8 字节。
/// 即使预算只剩半个 emoji，也不会截出半个 Character。
///
/// 默认 `.truncateInsertion` 在 evaluate 中只缩短本次插入内容，保留原有前后文；
/// 若没有可保留的插入结果或原有前后文已超预算，也可能拒绝。
/// normalize 没有编辑范围，超长时保留整段文本的可容纳前缀。
/// `.reject` 在两个入口都拒绝超出限制的整次操作，不截断。
///
/// ## 3. 手机号、验证码、证件号：保留前导零
///
/// ```swift
/// let digits = CharacterSet(charactersIn: "0123456789")
/// let phonePolicy = MKTextInputPolicy(maximumLength: 11, allowedCharacters: digits)
/// let codePolicy = MKTextInputPolicy(maximumLength: 6, allowedCharacters: digits)
/// let idPolicy = MKTextInputPolicy(
///     maximumLength: 18,
///     allowedCharacters: CharacterSet(charactersIn: "0123456789Xx")
/// )
/// let accountPolicy = MKTextInputPolicy(
///     maximumLength: 30,
///     allowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
/// )
/// ```
///
/// 这些字段保持默认 `.text`，因此 `00123` 仍是 `00123`，不要为它们使用 `.integer`。
/// 白名单只约束字符，不验证手机号号段、证件校验位或验证码有效性。
/// 显式 ASCII 数字集合与 CharacterSet.decimalDigits 不同，后者还包含其他文字体系中的十进制数字。
///
/// ## 4. 白名单外字符：拒绝或过滤
///
/// ```swift
/// let rejectNonDigits = MKTextInputPolicy(
///     allowedCharacters: CharacterSet(charactersIn: "0123456789"),
///     invalidCharacters: .reject
/// )
/// let filterNonDigits = MKTextInputPolicy(
///     allowedCharacters: CharacterSet(charactersIn: "0123456789"),
///     invalidCharacters: .remove
/// )
/// ```
///
/// 对于 `12a3`，前者拒绝，后者生成 `123` 的修正结果。
/// 过滤按完整 Character 执行：只要一个字符里的任一 Unicode scalar 不在白名单，就移除整个字符，
/// 不会拆出不完整的组合音标或 emoji。多项规则同时启用时，修正后的结果也必须满足其余规则。
///
/// ## 5. 整数、计数和可输入负数的整数
///
/// ```swift
/// let countPolicy = MKTextInputPolicy(maximumLength: 10, content: .integer())
/// let signedIntegerPolicy = MKTextInputPolicy(
///     maximumLength: 12,
///     content: .integer(allowsNegative: true)
/// )
/// ```
///
/// 数字规则仅接受 ASCII 数字，负号只能在开头，不支持 `+`、指数写法或千位分隔符。
/// 它会把 `00012` 规范化成 `12`，全零保留一个 `0`；不做 Int／Double 转换，不引入浮点精度损失。
/// 允许负数时 `-` 是合法的编辑草稿，结束编辑时不能只有负号。
/// maximumLength 仍统计整个文本，包含负号及小数分隔符，不是数值大小上限。
///
/// ## 6. 小数精度、负数、小数逗号及编辑阶段
///
/// ```swift
/// let oneFractionPolicy = MKTextInputPolicy(
///     maximumLength: 15,
///     content: .decimal(maximumFractionDigits: 1)
/// )
/// let signedAmountPolicy = MKTextInputPolicy(
///     content: .decimal(maximumFractionDigits: 2, allowsNegative: true)
/// )
/// let unlimitedFractionPolicy = MKTextInputPolicy(content: .decimal())
/// let zeroFractionPolicy = MKTextInputPolicy(content: .decimal(maximumFractionDigits: 0))
/// let commaPolicy = MKTextInputPolicy(content: .decimal(maximumFractionDigits: 2, separator: ","))
/// ```
///
/// 小数点默认为 `.`，不会跟随 Locale 自动变化；逗号配置只接受逗号，不同时接受句点。
/// 分隔符必须满足 Content.decimal 的单 scalar 配置要求，错误配置返回 invalidConfiguration。
/// maximumFractionDigits 为 nil 不限小数位，0 不允许小数位；负数是无效配置。
///
/// - evaluate：普通编辑若带入过多小数位，拒绝该次编辑，不偷偷舍弃用户输入的小数。
/// - normalize：整段文本小数位超限时截掉多余位数，不四舍五入。
/// - `.editing`：允许 `.`、`1.`；允许负数时也可保留 `-`、`-.` 等草稿。
/// - `.endEditing`：把 `.5` 变为 `0.5`、`1.` 变为 `1`，拒绝只有负号／小数点的草稿。
///
/// 若完全不希望出现小数点，使用 `.integer`；`.decimal(maximumFractionDigits: 0)` 在编辑中仍可保留末尾分隔符。
/// 非法数字格式（如多个分隔符、字母）会拒绝，不会猜测成另一个数字。
///
/// ## 7. 空白：保留、拒绝、修剪
///
/// ```swift
/// let keepWhitespace = MKTextInputPolicy(leadingWhitespace: .allow, trailingWhitespace: .allow)
/// let trimWhitespace = MKTextInputPolicy(leadingWhitespace: .trim, trailingWhitespace: .trim)
/// let rejectWhitespace = MKTextInputPolicy(leadingWhitespace: .reject, trailingWhitespace: .reject)
/// ```
///
/// 前导 `.trim` 在编辑时就清理；尾随 `.trim` 只在 `.endEditing` 清理，保留正常输入词间空格的能力。
/// 前导／尾随 `.reject` 在编辑期间就拒绝；这些选项不限制文本中间的空白。
/// 空白判断包括空格、制表符及换行；若对正文中的换行有要求，还需配置 lineBreaks。
/// 尾随 trim 不是“自动清理所有数字内的空格”，数字格式仍须合法。
///
/// ## 8. 换行：多行正文、单行输入与粘贴清理
///
/// ```swift
/// let multiline = MKTextInputPolicy(lineBreaks: .allow)
/// let rejectLineBreaks = MKTextInputPolicy(lineBreaks: .reject)
/// let removeLineBreaks = MKTextInputPolicy(lineBreaks: .remove)
/// let flattenLines = MKTextInputPolicy(lineBreaks: .replaceWithSpace)
/// ```
///
/// 这些规则覆盖 CR、LF、CRLF 及 Unicode 换行符；CRLF 替换时作为一个换行，变成一个空格。
/// `.remove` 会拼接两侧文本，`.replaceWithSpace` 保留词间隔；不会额外压缩文本已有的空格。
/// Return 收起键盘属于控件事件，在 shouldChange 的额外判断中处理；lineBreaks 也约束粘贴／程序输入，
/// 与仅拦截 replacementText == "\n" 的键盘行为并不相同。
///
/// ## 9. 自定义规则与提交校验的边界
///
/// ```swift
/// let noConsecutiveDots = MKTextInputPolicy(
///     maximumLength: 30,
///     lineBreaks: .reject,
///     customValidation: { text in !text.contains("..") }
/// )
/// ```
///
/// 闭包接收内置修正及长度处理之后的非空候选文本；不通过时返回 customValidation 拒绝原因。
/// 它是 `@Sendable` 的无副作用判断，不访问 UIView／ViewController，不捕获可变共享状态。
/// 编辑期间也会调用，必须容忍业务允许的未完成输入；不要直接把“完整邮箱／固定长度手机号”的
/// 提交正则放到这里，否则用户输入第一个字符时就可能被拒绝。
/// 必填、完整格式、数值范围、接口校验等在最终提交时另行判断。
///
/// ## 10. 复制规则、修改长度与应用到 Behavior
///
/// ```swift
/// let originalPolicy = MKTextInputPolicy(maximumLength: 20, leadingWhitespace: .trim)
/// var longerPolicy = originalPolicy
/// longerPolicy.maximumLength = 100
/// longerPolicy.lineBreaks = .remove
/// // originalPolicy 仍保持 20 字限制。控件已绑定时，用 Behavior.configure(text:policy:) 应用副本。
/// ```
///
/// Policy 是结构体，修改副本不会自动更新已绑定的 Behavior。
/// 它不保存控件文本、不记忆上次有效输入、不触发回调，也不处理输入法 markedTextRange。
///
/// ## 11. 单独使用 evaluate：键盘输入、删除、粘贴和选区替换
///
/// ```swift
/// let policy = MKTextInputPolicy(maximumLength: 5)
/// let decision = policy.evaluate(
///     currentText: "ABCD",
///     range: NSRange(location: 2, length: 0),
///     replacementText: "123456"
/// )
/// switch decision {
/// case .allow:
///     print("原始编辑可以交给系统执行")
/// case .reject(let reason):
///     print("保留旧文本：\(reason)")
/// case .replace(let text, let selection):
///     print(text, selection) // AB1CD；光标 UTF-16 偏移为 3。
/// }
/// ```
///
/// 删除使用空 replacementText；选区替换使用非零 range.length，先释放被替换内容的长度预算。
/// 三种 decision 都只是计算结果，不会修改控件。自行适配时，replace 必须同时写回文本和选区并交付有效值，
/// 不能仅返回 false 而忽略修正结果；建议交给 Behavior 统一完成。
///
/// ## 12. 单独使用 normalize：导入文本、候选提交与结束编辑
///
/// ```swift
/// let policy = MKTextInputPolicy(
///     content: .decimal(maximumFractionDigits: 2),
///     leadingWhitespace: .trim,
///     trailingWhitespace: .trim
/// )
/// let source = "  001.239  "
/// let result = policy.normalize(
///     text: source,
///     selection: NSRange(location: source.utf16.count, length: 0),
///     phase: .endEditing
/// )
/// if case .replace(let text, let selection) = result {
///     print(text, selection) // 1.23；选区跟随修正后的文本映射。
/// }
/// ```
///
/// 省略 phase 时是 `.editing`，不会执行尾随空白修剪、补整数位零等结束规则。
/// normalize 不知道原有编辑前后文，长度超限时只能截取整段前缀；不要用它代替 evaluate 的插入范围处理。
/// 仅做结束阶段合法性检查时也需处理 replace：它表示需要规范化，不等于拒绝。
/// 若在控件 delegate 中直接调用本类型，必须自行跳过尚未结束的候选输入；通常应使用 Behavior。
///
/// ## 13. 选区单位、拒绝原因与适用边界
///
/// 对于 `A😀B`，emoji 的范围是 `NSRange(location: 1, length: 2)`，末尾偏移是 4；
/// 无论 lengthMetric 选什么，range／selection 都用 UTF-16，不要拿 String.count 当 UIKit 光标偏移。
/// 越界、整数溢出式范围、拆开 UTF-16 代理对等返回 invalidRange。
/// 修正后的空选区吸附到完整 Character 边界，非空选区向外扩展；allow 不主动移动原始合法选区。
///
/// | 拒绝原因 | 检查点 |
/// | --- | --- |
/// | invalidConfiguration | 长度／小数位为负，或小数分隔符配置无效 |
/// | invalidRange | 输入范围或选区不合法 |
/// | lengthExceeded | 超预算且无法按所选策略接受 |
/// | invalidCharacters | 不符合白名单 |
/// | invalidNumber | 不符合整数／小数规则或结束时仍是未完成数字 |
/// | leadingWhitespace／trailingWhitespace | 前导／尾随空白被配置为拒绝 |
/// | lineBreak | 含有被配置为拒绝的换行 |
/// | customValidation | 自定义判断未通过 |
///
/// 规则组合按当前实现依次处理换行、白名单、首尾空白、数字格式、长度，最后检查完整结果和自定义判断。
/// 因此它不是任意格式的自动修复器：例如把空格排除在白名单外时，白名单可能先拒绝，不会先等待 trim 清理。
/// 它不负责富文本属性、原生撤销历史、必填、异步校验或业务提交行为。
public nonisolated struct MKTextInputPolicy {
    /// 长度的统计单位。所有模式都只在完整 `Character` 边界截断，不拆 emoji 或组合音标。
    public enum LengthMetric {
        /// 用户感知字符数，例如家庭 emoji 和 e + 组合音标各计一个。
        case characters
        /// UTF-16 code unit 数；例如普通 emoji 通常计两个。
        case utf16
        /// UTF-8 字节数，适用于有明确字节预算的输入。
        case utf8
    }

    public enum Overflow {
        /// 编辑时只缩短插入部分，保留原有前缀和后缀；整体规范化时截取文本前缀。
        case truncateInsertion
        /// 拒绝超出上限的整个操作。
        case reject
    }

    /// 数字规则会规范化多余前导零，不适用于需要保留原始位数的手机号或编号。
    /// 这些场景请使用 `.text` 配合 `allowedCharacters` 限制数字字符。
    public enum Content {
        case text
        /// `-` 可作为允许负数时的编辑中间态，结束编辑时必须包含数字。
        case integer(allowsNegative: Bool = false)
        /// 小数点、负号可作为编辑中间态；nil 表示不限制小数位。
        /// 分隔符须为单个非字母、非数字、非组合标记、非符号正负号、非空白的 Unicode scalar。
        /// 常见配置为 `"."` 或 `","`，不会根据当前 Locale 隐式改变。
        /// 按配置的原始 scalar 精确匹配，不接受其他 Unicode 规范等价写法。
        case decimal(maximumFractionDigits: Int? = nil, allowsNegative: Bool = false, separator: String = ".")
    }

    public enum InvalidCharacters {
        case reject
        /// 按完整 Character 移除；只要其中一个 Unicode scalar 不在白名单，就移除该字符。
        case remove
    }

    public enum Whitespace {
        case allow
        case reject
        /// 前导空白立即修剪，尾随空白仅在结束编辑时修剪，以便正常输入词间空格。
        case trim
    }

    public enum LineBreaks {
        case allow
        case reject
        case remove
        /// CRLF 作为一个换行处理，替换为一个空格。
        case replaceWithSpace
    }

    public enum Phase {
        case editing
        /// 额外修剪尾随空白，规范化 `.5`、`1.` 等小数，并拒绝只有负号或小数点的文本。
        case endEditing
    }

    public var maximumLength: Int?
    public var lengthMetric: LengthMetric
    public var overflow: Overflow
    public var content: Content
    public var allowedCharacters: CharacterSet?
    public var invalidCharacters: InvalidCharacters
    public var leadingWhitespace: Whitespace
    public var trailingWhitespace: Whitespace
    public var lineBreaks: LineBreaks
    /// 非空的最终候选文本才会传入。编辑期间也会调用，因此闭包应接受合法的未完成状态。
    /// 闭包应是无副作用的字符串判断，不访问控件，不依赖主线程。
    public var customValidation: (@Sendable (String) -> Bool)?

    /// 创建可组合的输入规则。
    ///
    /// - Parameters:
    ///   - maximumLength: 所选单位的最大长度，nil 不限制，0 只允许空文本，负数返回配置错误。
    ///   - lengthMetric: 默认使用 Swift Character 数，区别于 UIKit 选区使用的 UTF-16 单位。
    ///   - overflow: 默认截断插入内容；不丢失光标之后已有的文本。
    ///   - content: 普通文本、整数或小数；小数位限制也接受 0，负数配置无效。
    ///   - allowedCharacters: 可选 Unicode scalar 白名单。与数字、空白、换行规则同时生效。
    ///   - invalidCharacters: 遇到白名单之外的字符时，拒绝或按完整 Character 移除。
    ///   - leadingWhitespace: 对完整候选文本的前导空白规则，包含空格、制表符及换行。
    ///   - trailingWhitespace: `.trim` 在结束编辑时生效；`.reject` 在编辑时也生效。
    ///   - lineBreaks: 对换行的处理，包含 CRLF、Unicode 行分隔符。
    ///   - customValidation: 所有内置规则应用后的额外校验，空文本不调用。
    public init(maximumLength: Int? = nil,
         lengthMetric: LengthMetric = .characters,
         overflow: Overflow = .truncateInsertion,
         content: Content = .text,
         allowedCharacters: CharacterSet? = nil,
         invalidCharacters: InvalidCharacters = .reject,
         leadingWhitespace: Whitespace = .allow,
         trailingWhitespace: Whitespace = .allow,
         lineBreaks: LineBreaks = .allow,
         customValidation: (@Sendable (String) -> Bool)? = nil) {
        self.maximumLength = maximumLength
        self.lengthMetric = lengthMetric
        self.overflow = overflow
        self.content = content
        self.allowedCharacters = allowedCharacters
        self.invalidCharacters = invalidCharacters
        self.leadingWhitespace = leadingWhitespace
        self.trailingWhitespace = trailingWhitespace
        self.lineBreaks = lineBreaks
        self.customValidation = customValidation
    }

    /// 判断一次原生编辑；`range` 使用 UIKit 的 UTF-16 单位。
    ///
    /// `.allow` 交由系统应用原始替换；`.replace` 必须由适配器写回完整文本、选区并通知变化。
    /// 截断只作用于本次插入部分；选区被替换的文字先释放长度预算。
    public func evaluate(currentText: String, range: NSRange, replacementText: String) -> MKTextInputDecision {
        guard isConfigurationValid else { return .reject(.invalidConfiguration) }
        guard let stringRange = Self.validRange(range, in: currentText) else { return .reject(.invalidRange) }
        let candidate = currentText.replacingCharacters(in: stringRange, with: replacementText)
        var state = EditingState(text: candidate,
                                 selection: NSRange(location: range.location + replacementText.utf16.count, length: 0),
                                 insertionRange: NSRange(location: range.location, length: replacementText.utf16.count))
        if let reason = applyTextRules(to: &state, phase: .editing, normalizing: false) { return .reject(reason) }
        if let reason = applyLength(to: &state, preservingSurroundingText: true) { return .reject(reason) }
        // 截断后再次判断，不能因长度修剪产生不符合字符或数字规则的结果。
        if let reason = applyTextRules(to: &state, phase: .editing, normalizing: false) { return .reject(reason) }
        if let reason = finalValidation(of: state.text) { return .reject(reason) }
        if state.text.utf16.elementsEqual(candidate.utf16) { return .allow }
        if state.text.utf16.elementsEqual(currentText.utf16), measuredLength(candidate) > (maximumLength ?? Int.max) {
            return .reject(.lengthExceeded)
        }
        return .replace(text: state.text, selection: state.safeSelection)
    }

    /// 校正整段文本，用于候选词上屏、程序赋值或结束编辑。
    ///
    /// 与 `evaluate` 不同，没有替换范围可供保留，因此长度超限时截取整个文本的前缀；
    /// 小数位超限时截去多余小数位，不进行四舍五入。非法数字格式仍会拒绝，不猜测用户意图。
    /// 选区必须位于合法 UTF-16 边界；发生文本修正时，选区会映射到新文本的完整 Character 边界。
    /// 返回 `.allow` 时文本和原始选区均不变，不额外吸附光标。
    public func normalize(text: String, selection: NSRange, phase: Phase = .editing) -> MKTextInputDecision {
        guard isConfigurationValid else { return .reject(.invalidConfiguration) }
        guard Self.validRange(selection, in: text) != nil else { return .reject(.invalidRange) }
        var state = EditingState(text: text, selection: selection, insertionRange: nil)
        if let reason = applyTextRules(to: &state, phase: phase, normalizing: true) { return .reject(reason) }
        if let reason = applyLength(to: &state, preservingSurroundingText: false) { return .reject(reason) }
        if let reason = applyTextRules(to: &state, phase: phase, normalizing: true) { return .reject(reason) }
        if let reason = finalValidation(of: state.text) { return .reject(reason) }
        guard !state.text.utf16.elementsEqual(text.utf16) else { return .allow }
        return .replace(text: state.text, selection: state.safeSelection)
    }

    // MARK: - 配置与规则

    private var isConfigurationValid: Bool {
        if let maximumLength, maximumLength < 0 { return false }
        if case let .decimal(maximumFractionDigits, _, separator) = content {
            if let maximumFractionDigits, maximumFractionDigits < 0 { return false }
            guard separator.unicodeScalars.count == 1, let scalar = separator.unicodeScalars.first,
                  !CharacterSet.alphanumerics.contains(scalar),
                  !CharacterSet.nonBaseCharacters.contains(scalar),
                  !CharacterSet.whitespacesAndNewlines.contains(scalar),
                  !CharacterSet.controlCharacters.contains(scalar),
                  separator != "-", separator != "+" else { return false }
        }
        return true
    }

    private func applyTextRules(to state: inout EditingState, phase: Phase,
                                normalizing: Bool) -> MKTextInputDecision.Reason? {
        let hasLineBreak = state.text.unicodeScalars.contains { CharacterSet.newlines.contains($0) }
        if hasLineBreak {
            switch lineBreaks {
            case .allow: break
            case .reject: return .lineBreak
            case .remove, .replaceWithSpace:
                state.transformCharacters { character in
                    character.unicodeScalars.contains { CharacterSet.newlines.contains($0) }
                        ? (lineBreaks == .remove ? "" : " ") : String(character)
                }
            }
        }
        if let allowedCharacters {
            let containsInvalid = state.text.unicodeScalars.contains { !allowedCharacters.contains($0) }
            if containsInvalid {
                guard invalidCharacters == .remove else { return .invalidCharacters }
                state.transformCharacters { character in
                    character.unicodeScalars.allSatisfy { allowedCharacters.contains($0) } ? String(character) : ""
                }
            }
        }
        let leadingCount = state.text.prefix(while: Self.isWhitespace).utf16.count
        if leadingCount > 0 {
            switch leadingWhitespace {
            case .allow: break
            case .reject: return .leadingWhitespace
            case .trim: state.replace(NSRange(location: 0, length: leadingCount), with: "")
            }
        }
        let trailingCount = state.text.reversed().prefix(while: Self.isWhitespace)
            .reduce(0) { $0 + String($1).utf16.count }
        if trailingCount > 0 {
            switch trailingWhitespace {
            case .allow: break
            case .reject: return .trailingWhitespace
            case .trim:
                if phase == .endEditing {
                    state.replace(NSRange(location: state.text.utf16.count - trailingCount, length: trailingCount), with: "")
                }
            }
        }
        return applyNumberRules(to: &state, phase: phase, normalizing: normalizing)
    }

    private func applyNumberRules(to state: inout EditingState, phase: Phase,
                                  normalizing: Bool) -> MKTextInputDecision.Reason? {
        let allowsNegative: Bool
        let separator: String?
        let fractionLimit: Int?
        switch content {
        case .text: return nil
        case let .integer(negative):
            allowsNegative = negative; separator = nil; fractionLimit = nil
        case let .decimal(limit, negative, decimalSeparator):
            allowsNegative = negative; separator = decimalSeparator; fractionLimit = limit
        }
        guard !state.text.isEmpty else { return nil }
        let signLength = state.text.unicodeScalars.first?.value == 0x2D ? 1 : 0
        if signLength > 0, !allowsNegative { return .invalidNumber }
        let magnitude = String(state.text.unicodeScalars.dropFirst(signLength))
        let pieces: [String]
        if let scalar = separator?.unicodeScalars.first {
            // Foundation 的字符串分割会匹配规范等价形式，可能与配置分隔符的 UTF-16 宽度不同。
            // 按单个原始 scalar 分割，后续小数位截断才能使用配置的精确偏移。
            pieces = magnitude.unicodeScalars.split(separator: scalar, omittingEmptySubsequences: false).map(String.init)
        } else {
            pieces = [magnitude]
        }
        guard pieces.count <= 2,
              pieces.allSatisfy({ $0.utf8.allSatisfy { $0 >= 48 && $0 <= 57 } }) else { return .invalidNumber }
        if phase == .endEditing, !pieces.contains(where: { !$0.isEmpty }) { return .invalidNumber }
        if pieces.count == 2, let fractionLimit, pieces[1].count > fractionLimit {
            guard normalizing else { return .invalidNumber }
            let location = signLength + pieces[0].utf16.count + (separator?.utf16.count ?? 0) + fractionLimit
            state.replace(NSRange(location: location, length: pieces[1].utf16.count - fractionLimit), with: "")
        }
        // 删除多余前导零时保留一个零，不用 Double/Decimal 转换，避免精度和范围变化。
        let redundantZeroCount = max(0, pieces[0].prefix(while: { $0 == "0" }).count - (pieces[0].allSatisfy { $0 == "0" } ? 1 : 0))
        if redundantZeroCount > 0 {
            state.replace(NSRange(location: signLength, length: redundantZeroCount), with: "")
        }
        if phase == .endEditing, let separator {
            let sign = state.text.unicodeScalars.first?.value == 0x2D ? 1 : 0
            if state.text.unicodeScalars.dropFirst(sign).first == separator.unicodeScalars.first {
                state.replace(NSRange(location: sign, length: 0), with: "0")
            }
            if state.text.unicodeScalars.last == separator.unicodeScalars.first {
                state.replace(NSRange(location: state.text.utf16.count - separator.utf16.count,
                                      length: separator.utf16.count), with: "")
            }
        }
        return nil
    }

    private func applyLength(to state: inout EditingState,
                             preservingSurroundingText: Bool) -> MKTextInputDecision.Reason? {
        guard let maximumLength, measuredLength(state.text) > maximumLength else { return nil }
        guard overflow == .truncateInsertion else { return .lengthExceeded }
        if preservingSurroundingText, let insertion = state.insertionRange,
           let range = Self.validRange(insertion, in: state.text) {
            let prefix = String(state.text[..<range.lowerBound])
            let suffix = String(state.text[range.upperBound...])
            let insertedText = String(state.text[range])
            let kept: String
            // ASCII 排除 CR/LF 后每字节恰好一个 Character，可使用加性预算；
            // CRLF、组合音标、ZWJ 等可能跨连接点合并，必须测量实际拼接结果。
            let isIndependentASCII = state.text.utf8.allSatisfy { $0 < 0x80 && $0 != 0x0D && $0 != 0x0A }
            if lengthMetric == .characters, !isIndependentASCII {
                guard let fittingText = fittingCharacterPrefix(insertedText, prefix: prefix, suffix: suffix,
                                                               maximumLength: maximumLength) else { return .lengthExceeded }
                kept = fittingText
            } else {
                let budget = maximumLength - measuredLength(prefix) - measuredLength(suffix)
                guard budget >= 0 else { return .lengthExceeded }
                kept = limitedPrefix(insertedText, budget: budget)
            }
            state.replace(insertion, with: kept)
        } else {
            let kept = limitedPrefix(state.text, budget: maximumLength)
            state.replace(NSRange(location: kept.utf16.count, length: state.text.utf16.count - kept.utf16.count), with: "")
        }
        return nil
    }

    /// 查找能保留原有前后文的最长完整插入前缀，不假定拼接后的 Character 数单调。
    ///
    /// 先用 head 的真实 Character 边界剪枝：追加 suffix 不会抹去 head 内已有的边界，
    /// 因此超出 head 前 maximumLength 个 Character 的插入位置必定无解。
    /// 仅对剪枝后的完整插入前缀逆序实测，首次满足即为最长结果。
    ///
    /// 长粘贴的尾部只遍历一次；候选数取决于长度预算。复杂 Unicode 的最坏成本仍与
    /// 候选数及既有 suffix 长度有关，避免使用不可靠的二分或写死 Unicode 合并上界。
    private func fittingCharacterPrefix(_ insertedText: String, prefix: String, suffix: String,
                                         maximumLength: Int) -> String? {
        // 可打印 ASCII 和统一汉字均为 GCB Other，且不携带 emoji、RI、Indic 连接状态。
        // 第一个字符已经隔开前后文，其后每个字符恰好增加一个 Character；边界合并由实测计入。
        let scalars = insertedText.unicodeScalars
        if let first = scalars.first,
           scalars.allSatisfy({ (0x20...0x7E).contains($0.value) || $0.properties.isUnifiedIdeograph }) {
            let firstCount = (prefix + String(first) + suffix).count
            if firstCount <= maximumLength {
                let count = min(scalars.count, maximumLength - firstCount + 1)
                let candidate = String(insertedText.prefix(count))
                if (prefix + candidate + suffix).count == firstCount + (count - 1) { return candidate }
            } else if (prefix + suffix).count <= maximumLength {
                // 空插入不会隔开前后文，必须独立测量，不能套用非空前缀的加性预算。
                return ""
            }
        }

        let head = prefix + insertedText
        let cutoff = head.index(head.startIndex, offsetBy: maximumLength, limitedBy: head.endIndex) ?? head.endIndex
        let insertedUTF16Budget = cutoff.utf16Offset(in: head) - prefix.utf16.count
        guard insertedUTF16Budget >= 0 else { return nil }

        // String.Index 只用于产生它的 String；累计 UTF-16 偏移用来对照 head 的预算。
        var endpoints = [insertedText.startIndex]
        var index = insertedText.startIndex
        var utf16Offset = 0
        for character in insertedText {
            utf16Offset += String(character).utf16.count
            guard utf16Offset <= insertedUTF16Budget else { break }
            index = insertedText.index(after: index)
            endpoints.append(index)
        }
        for endpoint in endpoints.reversed() {
            let candidate = String(insertedText[..<endpoint])
            if (prefix + candidate + suffix).count <= maximumLength { return candidate }
        }
        return nil
    }

    private func finalValidation(of text: String) -> MKTextInputDecision.Reason? {
        if let maximumLength, measuredLength(text) > maximumLength { return .lengthExceeded }
        // 数字规范化可能补出整数位 0，修正后的字符仍须满足显式白名单。
        if let allowedCharacters, text.unicodeScalars.contains(where: { !allowedCharacters.contains($0) }) {
            return .invalidCharacters
        }
        if !text.isEmpty, let customValidation, !customValidation(text) { return .customValidation }
        return nil
    }

    private func measuredLength(_ text: String) -> Int {
        switch lengthMetric {
        case .characters: return text.count
        case .utf16: return text.utf16.count
        case .utf8: return text.utf8.count
        }
    }

    private func limitedPrefix(_ text: String, budget: Int) -> String {
        var cost = 0
        var end = text.startIndex
        for character in text {
            let nextCost = measuredLength(String(character))
            guard nextCost <= budget - cost else { break }
            cost += nextCost
            end = text.index(after: end)
        }
        return String(text[..<end])
    }

    private static func isWhitespace(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { CharacterSet.whitespacesAndNewlines.contains($0) }
    }

    /// 先作减法判断范围，避免 NSMaxRange 在错误的外部输入下发生整数溢出。
    private static func validRange(_ range: NSRange, in text: String) -> Range<String.Index>? {
        let length = text.utf16.count
        guard range.location >= 0, range.length >= 0, range.location <= length,
              range.length <= length - range.location else { return nil }
        // Foundation 的空 range 转换不一定拒绝代理对内部的位置，显式检查两个端点。
        for offset in [range.location, range.location + range.length] where offset > 0 && offset < length {
            let index = text.utf16.index(text.utf16.startIndex, offsetBy: offset)
            if (0xDC00...0xDFFF).contains(text.utf16[index]) { return nil }
        }
        return Range(range, in: text)
    }

    // MARK: - 文本修正与选区映射

    /// 跟踪修正前后的 UTF-16 选区和本次插入范围，不引用控件。
    private struct EditingState {
        var text: String
        var selection: NSRange
        var insertionRange: NSRange?

        /// 单次构造变换后的文本，使用原始 UTF-16 偏移映射选区和插入范围。
        /// 不为每个字符重新查找 String.Index，避免大段 Unicode 粘贴时反复扫描。
        mutating func transformCharacters(_ transform: (Character) -> String) {
            var anchors = [selection.location, selection.location + selection.length]
            if let insertionRange {
                anchors.append(insertionRange.location)
                anchors.append(insertionRange.location + insertionRange.length)
            }
            let originalAnchors = anchors
            var transformed = ""
            transformed.reserveCapacity(text.utf8.count)
            var offset = 0
            var transformedOffset = 0
            for character in text {
                let original = String(character)
                let replacement = transform(character)
                let originalLength = original.utf16.count
                let replacementLength = replacement.utf16.count
                if !replacement.utf16.elementsEqual(original.utf16) {
                    let end = offset + originalLength
                    for index in anchors.indices {
                        let anchor = originalAnchors[index]
                        // 起点属于变换之前；内部及结束位置跟随替换内容的末尾。
                        if anchor > offset {
                            if anchor <= end {
                                anchors[index] = transformedOffset + replacementLength
                            } else {
                                anchors[index] += replacementLength - originalLength
                            }
                        }
                    }
                }
                transformed.append(replacement)
                offset += originalLength
                transformedOffset += replacementLength
            }
            text = transformed
            selection = NSRange(location: anchors[0], length: max(0, anchors[1] - anchors[0]))
            if insertionRange != nil {
                insertionRange = NSRange(location: anchors[2], length: max(0, anchors[3] - anchors[2]))
            }
        }

        mutating func replace(_ range: NSRange, with replacement: String) {
            guard let stringRange = MKTextInputPolicy.validRange(range, in: text) else { return }
            let oldEnd = range.location + range.length
            let newLength = replacement.utf16.count
            func mapped(_ position: Int) -> Int {
                if position <= range.location { return position }
                if position <= oldEnd { return range.location + newLength }
                return position - range.length + newLength
            }
            let selectionStart = mapped(selection.location)
            let selectionEnd = mapped(selection.location + selection.length)
            selection = NSRange(location: selectionStart, length: max(0, selectionEnd - selectionStart))
            if let insertionRange {
                let start = mapped(insertionRange.location)
                let end = mapped(insertionRange.location + insertionRange.length)
                self.insertionRange = NSRange(location: start, length: max(0, end - start))
            }
            text.replaceSubrange(stringRange, with: replacement)
        }

        /// 光标向后吸附到 Character 边界；非空选区向外扩展，避免将组合字符选中一半。
        var safeSelection: NSRange {
            var boundaries = [0]
            var offset = 0
            for character in text {
                offset += String(character).utf16.count
                boundaries.append(offset)
            }
            let start: Int
            let end = boundaries.first(where: { $0 >= selection.location + selection.length }) ?? offset
            if selection.length == 0 {
                start = end
            } else {
                start = boundaries.last(where: { $0 <= selection.location }) ?? 0
            }
            return NSRange(location: start, length: end - start)
        }
    }
}
