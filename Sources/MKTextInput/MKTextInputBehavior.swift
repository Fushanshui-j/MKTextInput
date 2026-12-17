import UIKit

/// 为单个 UITextField 或 UITextView 应用输入规则，并交付最终有效文本。
///
/// ## 使用前先确定三个职责
///
/// - `MKTextInputPolicy`：值类型，只描述规则、计算允许／拒绝／修正结果，不操作控件。
/// - `MKTextInputBehavior`：引用类型，为一个控件保存文本和选区快照、处理候选输入并交付结果。
/// - 页面或输入组件：强持有 Behavior，转发系统事件，在 `onTextChange` 中更新模型、计数或代理。
///
/// 所有调用都在主线程／MainActor 上执行。一个控件对应一个 Behavior，多个输入框分别创建；
/// 不要在每次 delegate 回调中重新创建，否则会丢失回滚基准和输入法状态。
/// Behavior 弱引用控件，不接管 delegate、inputDelegate，也不伪造系统通知或编辑事件。
/// 以下案例只展示输入接入，控件布局由页面负责。规则的完整配方见 `MKTextInputPolicy` 顶部。
///
/// ## 1. UITextField：完整接入
///
/// ```swift
/// @MainActor
/// final class MKTextFieldExampleViewController: UIViewController, UITextFieldDelegate {
///     private let textField = UITextField()
///     private var currentText = ""
///     private lazy var inputBehavior = MKTextInputBehavior(
///         textField: textField,
///         policy: .init(maximumLength: 20, leadingWhitespace: .trim)
///     )
///
///     override func viewDidLoad() {
///         super.viewDidLoad()
///         textField.delegate = self
///         textField.addTarget(self, action: #selector(textFieldDidChange(_:)), for: .editingChanged)
///         // 在用户开始候选输入之前创建，记录最初的稳定文本及选区。
///         inputBehavior.onTextChange = { [weak self] text in
///             self?.currentText = text
///             // 在这里更新模型、字数统计、按钮状态或调用组件已有的代理方法。
///         }
///         inputBehavior.onRejection = { reason in
///             print("输入被拒绝：\(reason)")
///         }
///     }
///
///     func textField(_ textField: UITextField,
///                    shouldChangeCharactersIn range: NSRange,
///                    replacementString string: String) -> Bool {
///         return inputBehavior.shouldChangeText(in: range, replacementText: string)
///     }
///
///     @objc private func textFieldDidChange(_ textField: UITextField) {
///         inputBehavior.textDidChange()
///     }
///
///     func textFieldDidChangeSelection(_ textField: UITextField) {
///         inputBehavior.selectionDidChange()
///     }
///
///     func textFieldDidEndEditing(_ textField: UITextField) {
///         inputBehavior.textDidEndEditing()
///     }
///
///     func textFieldShouldReturn(_ textField: UITextField) -> Bool {
///         textField.resignFirstResponder()
///         return true
///     }
/// }
/// ```
///
/// `shouldChangeText` 返回 `true` 时交给 UIKit 编辑，后续仍要转发 `.editingChanged`。
/// 返回 `false` 可能是拒绝输入，也可能是 Behavior 已经写入修正结果，例如截断超长粘贴。
/// 所以业务更新放在 `onTextChange`，不要只在 `.editingChanged` 中读取文本并写模型。
///
/// ## 2. UITextView／IQTextView：完整接入
///
/// IQTextView 是 UITextView 子类，接入方式相同。下面允许正文换行；单行限制见案例 8。
///
/// ```swift
/// @MainActor
/// final class MKTextViewExampleViewController: UIViewController, UITextViewDelegate {
///     private let textView = UITextView()
///     private var currentText = ""
///     private lazy var inputBehavior = MKTextInputBehavior(
///         textView: textView,
///         policy: .init(maximumLength: 200, leadingWhitespace: .trim)
///     )
///
///     override func viewDidLoad() {
///         super.viewDidLoad()
///         textView.delegate = self
///         inputBehavior.onTextChange = { [weak self] text in
///             self?.currentText = text
///             // 字数、动态高度及对外代理通知也使用这里的有效文本。
///         }
///     }
///
///     func textView(_ textView: UITextView,
///                   shouldChangeTextIn range: NSRange,
///                   replacementText text: String) -> Bool {
///         return inputBehavior.shouldChangeText(in: range, replacementText: text)
///     }
///
///     func textViewDidChange(_ textView: UITextView) {
///         inputBehavior.textDidChange()
///     }
///
///     func textViewDidChangeSelection(_ textView: UITextView) {
///         inputBehavior.selectionDidChange()
///     }
///
///     func textViewDidEndEditing(_ textView: UITextView) {
///         inputBehavior.textDidEndEditing()
///     }
/// }
/// ```
///
/// ## 3. 原有 delegate、Target-Action 与 Rx 如何配合
///
/// 保留原有 delegate 或 Target-Action，按上面四类事件转发即可；Behavior 不要求替换这些机制。
/// 若原生事件由 Rx 订阅接收，也应在相应事件中调用 `textDidChange()`，并保证转发不缺失。
/// `onTextChange` 是有效文本的统一出口；需要 Rx 数据流时，在该闭包中转发给页面已有的 Relay／Subject。
///
/// 不要把 `textField.rx.text`、`textView.rx.text` 或系统文本变化通知直接等同于这个有效文本出口：
/// 原生流可能包含候选内容，也不能保证收到 Behavior 在 shouldChange 中主动修正时的完整事件。
/// Behavior 不补发 `.editingChanged`、delegate 或通知。同一变化被重复转发会去重，不会重复交付相同文本。
/// `onTextChange` 每个实例只有一个；设置新闭包会替换旧闭包，需要多个消费者时在同一个闭包内分发。
/// 闭包弱引用页面／Cell，避免“持有者 → Behavior → 闭包 → 持有者”的循环引用。
///
/// ## 4. 初始化、可信模型回填、Cell 复用与动态规则
///
/// 初始化只记录当前控件内容，既不校验／改写，也不回调；已有文本是可信初值。
/// 绑定后，可信模型回填使用 `configure`，不要直接给控件的 text／attributedText 赋值。
/// 下面的代码片段沿用案例 1 的属性，在页面方法中执行。
///
/// ```swift
/// let nextText = "下一条已有内容"
/// let nextPolicy = MKTextInputPolicy(maximumLength: 50, leadingWhitespace: .trim)
/// if inputBehavior.configure(text: nextText, policy: nextPolicy) {
///     // configure 不发送回调，模型应由调用方持有这份回填值。
///     currentText = nextText
/// }
/// ```
///
/// `configure` 同步替换规则、文本及回滚／去重基准；相同文本保留当前选区，新文本默认将光标放在末尾。
/// 它不清理空白、不截断、不检查数字，不能拿它代替需要校验的用户输入或外部输入。
/// 若规则变严格，已有初值不会立即被裁剪；后续编辑、结束编辑仍按新规则执行。
/// 候选输入中、正在主动写入或控件已释放时返回 `false`，不会排队重试；需要时由调用方在合适时机再回填。
///
/// Cell 换绑另一业务条目前，先结束旧控件编辑，再切换条目身份并 configure，避免旧输入事件写入新条目。
/// 切勿让两个控件或两个正在展示的 Cell 共用一个 Behavior，也不要在复用时沿用上一条目的输入快照。
/// 规则是值类型，不能直接修改 `inputBehavior.policy`；复制规则后用 configure 同步应用。
///
/// ```swift
/// textField.resignFirstResponder() // 切换条目身份之前先结束旧条目的编辑。
/// var nextPolicy = inputBehavior.policy
/// nextPolicy.maximumLength = 100
/// inputBehavior.configure(text: "另一条目的内容", policy: nextPolicy)
/// ```
///
/// ## 5. 需要校验的程序输入：粘贴导入、语音结果与指定光标
///
/// ```swift
/// let accepted = inputBehavior.setText("  外部导入的内容")
/// print(accepted) // 接受或修正后为 true；规则拒绝、候选输入中等情况为 false。
///
/// // 选区始终使用 UTF-16 偏移；这里把光标放在 emoji 后面。
/// inputBehavior.setText("A😀B", selection: NSRange(location: 3, length: 0))
/// let displayedText = inputBehavior.text // 当前控件文本；控件释放后为 nil。
/// print(displayedText ?? "")
/// ```
///
/// `setText` 校验整段文本，允许修正时写回并更新内部基准；拒绝时保持原控件内容。
/// 默认在实际文本变化时同步调用 `onTextChange`，相同文本不重复回调；不要再手动补发业务更新。
/// 去重按 UTF-16 原始内容比较，编码不同的 Unicode 规范等价字符串仍可能被视为变化。
/// `text` 只是当前控件内容，候选输入期间也可能是未提交文本；需要有效值时使用 `onTextChange` 保存的模型值。
/// 一次成功的 setText 表示配置一份新内容；若设入 `-` 等未完成数字草稿，结束编辑失败会回到空文本，
/// 不会恢复上一条目的完整值。若是连续的用户编辑，则回到当前编辑过程最近一次可完成的文本。
///
/// ## 6. 静默设值、字数统计与逐字动画
///
/// ```swift
/// // 仍校验并同步内部基准，只是不交付 onTextChange；例如模型已经保存了完整结果。
/// if inputBehavior.setText("动画当前帧", notifyChange: false) {
///     let count = inputBehavior.text?.count ?? 0
///     print(count) // 静默设值需要的计数／高度刷新，由调用方主动执行。
/// }
/// ```
///
/// 静默设值也会更新去重基准，后续转发 `textDidChange()` 不会补发刚才被静默的变化。
/// 逐字动画的每一帧应通过 `setText(..., notifyChange: false)`，或对可信展示值使用 configure；
/// 不要直接赋值后期待 Behavior 自动发现变化。动画完成的业务通知由动画持有者明确发出。
/// 如果需要每帧都更新业务模型，则保留 setText 的默认通知，不要同时再手动交付同一结果。
///
/// ## 7. 输入法候选保护与用户明确清空
///
/// 中文拼音等候选输入期间，Behavior 不截断、不修正、不交付候选值；
/// 候选结束后，转发的文本／选区变化会触发完整校验。必须转发 selectionDidChange 来补足提交时机。
/// 普通光标移动只更新选区基准，不触发文本回调。setText、configure 在候选输入中都会返回 false。
///
/// 用户点击“清空”属于明确操作，可以先结束候选，再调用 setText：
///
/// ```swift
/// textField.unmarkText()
/// inputBehavior.setText("")
/// textField.becomeFirstResponder()
/// ```
///
/// UITextView 同样使用 `textView.unmarkText()` 后再 setText。不要为了普通模型刷新而调用 unmarkText，
/// 那会主动结束用户正在进行的候选输入；也不要使用派发编辑事件的办法绕过候选保护。
///
/// ## 8. 自定义 Return／额外拒绝条件
///
/// 额外条件先判断，再交给 Behavior，避免它已写入并通知后又被外层拒绝。
/// 下面的方法替换案例 2 的 shouldChange；它仅拦截键盘 Return。若粘贴的换行也不能出现，
/// 还应把规则的 `lineBreaks` 设为 `.reject`、`.remove` 或 `.replaceWithSpace`。
///
/// ```swift
/// func textView(_ textView: UITextView,
///               shouldChangeTextIn range: NSRange,
///               replacementText text: String) -> Bool {
///     if text == "\n" {
///         textView.resignFirstResponder()
///         return false
///     }
///     return inputBehavior.shouldChangeText(in: range, replacementText: text)
/// }
/// ```
///
/// ## 9. 密码输入的两种编辑方式
///
/// ```swift
/// let passwordField = UITextField()
/// passwordField.isSecureTextEntry = true
/// let passwordBehavior = MKTextInputBehavior(
///     textField: passwordField,
///     policy: .init(maximumLength: 32),
///     secureTextEntryHandling: .preserveExistingText
/// )
/// // 把 passwordBehavior 保存在持有者属性中，并按案例 1 转发这个控件的事件。
/// ```
///
/// 默认 `.system` 保留 UIKit 的密码编辑行为；`.preserveExistingText` 仅在控件开启安全输入时，
/// 按 delegate 范围手动应用允许的单选区编辑，保留现有文本并通过 onTextChange 通知，随后返回 false。
/// 该配置不会替你打开 isSecureTextEntry，也不负责密码强度或提交校验。
///
/// ## 10. 支持多个选区的系统编辑回调
///
/// 在提供 `[NSValue]` 选区的系统 shouldChange 代理中，按下面的方式转发；这里的方法名是适配示例，
/// 不是 UIKit 代理签名，具体系统代理与可用版本由接入页面决定。
///
/// ```swift
/// func shouldChangeMultipleRanges(_ ranges: [NSValue], replacementText: String) -> Bool {
///     return inputBehavior.shouldChangeText(
///         in: ranges.map(\.rangeValue),
///         replacementText: replacementText
///     )
/// }
/// ```
///
/// 多选区入口不猜测系统实际编辑哪个范围，先检查范围，再让 UIKit 执行；
/// 系统完成后仍必须转发 textDidChange，最终不符合规则时回滚，不承诺保留部分多选区编辑结果。
/// 单个范围会走普通 shouldChange 逻辑；所有范围均为 UTF-16 单位。
///
/// ## 11. 结束编辑、拒绝回调及适用边界
///
/// `textDidEndEditing()` 会执行尾空白修剪、数字补零／去掉末尾小数点等结束规则；
/// 它不主动收起键盘，也不阻止页面跳转。返回 false 可能是规则拒绝并回滚，也可能仍处于候选输入等状态。
/// `onRejection` 交付机器可读原因；shouldChange 拒绝时原编辑尚未执行，最终文本校验拒绝时会恢复回滚基准。
/// 空文本允许输入；必填、邮箱完整性、身份证校验、数值业务范围等仍由页面在提交时判断。
/// 本类型只处理纯文本，主动修正／程序设值不保证保留富文本属性和原生撤销历史。
@MainActor
public final class MKTextInputBehavior {
    /// 安全文本输入的编辑方式，不改变控件的 isSecureTextEntry。
    public enum SecureTextEntryHandling {
        /// 保留 UIKit 的密码输入行为。
        case system
        /// 按 delegate 提供的范围手动替换，保留现有密码文本并同步通知。
        case preserveExistingText
    }

    public private(set) var policy: MKTextInputPolicy
    public let secureTextEntryHandling: SecureTextEntryHandling

    /// 最终有效文本发生变化后同步调用，输入法候选内容不会交付到这里。
    ///
    /// 普通输入、修正输入及程序设值统一通过此回调交付，不需要调用方再补发文本回调。
    public var onTextChange: ((String) -> Void)?

    /// 输入被规则拒绝时调用；回调之前已恢复稳定文本与选区。
    public var onRejection: ((MKTextInputDecision.Reason) -> Void)?

    /// 当前控件中的文本；控件释放后为 nil。
    public var text: String? { currentSnapshot?.text }

    private weak var textField: UITextField?
    private weak var textView: UITextView?
    private var stableSnapshot: Snapshot
    private var completedSnapshot: Snapshot
    private var lastReportedText: String
    private var isApplyingChange = false
    private var wasComposing = false

    public init(textField: UITextField,
         policy: MKTextInputPolicy,
         secureTextEntryHandling: SecureTextEntryHandling = .system) {
        self.textField = textField
        self.policy = policy
        self.secureTextEntryHandling = secureTextEntryHandling
        let snapshot = Self.snapshot(text: textField.text ?? "", input: textField)
        stableSnapshot = snapshot
        completedSnapshot = snapshot
        lastReportedText = snapshot.text
    }

    public init(textView: UITextView,
         policy: MKTextInputPolicy,
         secureTextEntryHandling: SecureTextEntryHandling = .system) {
        self.textView = textView
        self.policy = policy
        self.secureTextEntryHandling = secureTextEntryHandling
        let snapshot = Self.snapshot(text: textView.text ?? "", input: textView)
        stableSnapshot = snapshot
        completedSnapshot = snapshot
        lastReportedText = snapshot.text
    }

    /// 从单选区 shouldChange 代理转发本次编辑。
    ///
    /// 返回 true 时不修改控件，交由 UIKit 编辑，之后需转发 textDidChange。
    /// 返回 false 时可能拒绝输入，也可能已经应用修正并通过 onTextChange 交付结果。
    public func shouldChangeText(in range: NSRange, replacementText: String) -> Bool {
        guard !isApplyingChange, let input = textInput, let snapshot = currentSnapshot else { return false }
        if input.markedTextRange != nil {
            wasComposing = true
            return true
        }
        finishCompositionIfNeeded()
        // 输入法提交时可能已规范化文本，旧范围不能继续应用到新字符串。
        guard let current = currentSnapshot, Self.hasSameText(current.text, snapshot.text) else { return false }
        rememberSelection(snapshot)

        switch policy.evaluate(currentText: snapshot.text, range: range, replacementText: replacementText) {
        case .allow:
            if preservesSecureText, let stringRange = Range(range, in: snapshot.text) {
                let text = snapshot.text.replacingCharacters(in: stringRange, with: replacementText)
                let selection = NSRange(location: range.location + replacementText.utf16.count, length: 0)
                accept(Snapshot(text: text, selection: selection), notifyChange: true)
                return false
            }
            return true
        case .reject(let reason):
            onRejection?(reason)
            return false
        case .replace(let text, let selection):
            accept(Snapshot(text: text, selection: selection), notifyChange: true)
            return false
        }
    }

    /// 从支持多个选区的 shouldChange 代理转发编辑。
    ///
    /// UIKit 决定实际插入哪个选区。这里仅检查范围合法性，不自行猜测插入位置。
    /// 必须继续转发 textDidChange，在系统完成编辑后统一校验；不符合规则时回滚。
    /// UIKit 的 [NSValue] 参数可使用 ranges.map(\.rangeValue) 转换。
    public func shouldChangeText(in ranges: [NSRange], replacementText: String) -> Bool {
        guard !isApplyingChange, let input = textInput, let snapshot = currentSnapshot else { return false }
        guard !ranges.isEmpty, ranges.allSatisfy({ Self.isValid($0, in: snapshot.text) }) else {
            onRejection?(.invalidRange)
            return false
        }
        if ranges.count == 1, let range = ranges.first {
            return shouldChangeText(in: range, replacementText: replacementText)
        }
        if input.markedTextRange != nil {
            wasComposing = true
        } else {
            finishCompositionIfNeeded()
            guard let current = currentSnapshot, Self.hasSameText(current.text, snapshot.text) else { return false }
            rememberSelection(snapshot)
        }
        return true
    }

    /// 从 editingChanged 或 textViewDidChange 转发。
    ///
    /// 候选输入期间保持原文；候选结束后修正、接受或回滚整个文本。
    public func textDidChange() {
        guard !isApplyingChange, let input = textInput, let snapshot = currentSnapshot else { return }
        guard input.markedTextRange == nil else {
            wasComposing = true
            return
        }
        wasComposing = false
        resolve(snapshot, phase: .editing, rollback: stableSnapshot)
    }

    /// 从 didChangeSelection 转发，补上部分输入法仅改变候选范围的提交时机。
    ///
    /// 普通光标移动不触发文本回调。
    public func selectionDidChange() {
        guard !isApplyingChange, let input = textInput, let snapshot = currentSnapshot else { return }
        if input.markedTextRange != nil {
            wasComposing = true
        } else if wasComposing {
            textDidChange()
        } else {
            rememberSelection(snapshot)
        }
    }

    /// 从 didEndEditing 转发，执行尾空白清理、完整数字检查等结束编辑规则。
    ///
    /// 本方法不会主动收起键盘。若候选输入仍未结束，返回 false 且保持候选原文。
    @discardableResult
    public func textDidEndEditing() -> Bool {
        guard !isApplyingChange, let input = textInput, let snapshot = currentSnapshot,
              input.markedTextRange == nil else { return false }
        wasComposing = false
        return resolve(snapshot, phase: .endEditing, rollback: completedSnapshot)
    }

    /// 静默配置一份已有数据及其规则，用于首次展示、动态长度和控件复用。
    ///
    /// 与初始化相同，text 被视为可信初值，不校验、不修剪、不交付 onTextChange。
    /// 需要校验程序提供的新内容时使用 setText。候选输入期间不修改内容或规则。
    @discardableResult // 调用方可以忽略候选输入期间未执行回填的结果。
    public func configure(text: String, policy: MKTextInputPolicy) -> Bool { // 同步替换规则与可信数据，避免跨条目继承快照。
        guard !isApplyingChange, let input = textInput, let current = currentSnapshot, // 确认控件仍存在且没有正在执行其他主动写入。
              input.markedTextRange == nil else { return false } // 候选输入尚未提交时保留用户正在组合的文本及原规则。
        let selection = Self.hasSameText(current.text, text) // 相同文本的重复渲染不应将用户光标移到末尾。
            ? current.selection : NSRange(location: text.utf16.count, length: 0) // 新内容从末尾开始编辑，相同内容保留当前选区。
        let snapshot = Snapshot(text: text, selection: selection) // 将可信初值和匹配的 UTF-16 选区绑定。
        self.policy = policy // 使用本次数据对应的规则，后续编辑与结束编辑都遵循该规则。
        apply(snapshot) // 在内部写入保护下同步控件，避免选区回调处理旧的快照。
        stableSnapshot = snapshot // 为新条目建立编辑失败时的回滚基准。
        completedSnapshot = snapshot // 初值与初始化一样可信，结束编辑失败也不恢复上一条目的值。
        lastReportedText = text // 静默回填仍更新去重基准，后续事件不会重复交付初值。
        wasComposing = false // 新数据不继承上一轮输入法组合状态。
        return true // 规则、控件和内部快照已完成同步。
    } // 结束可信数据的静默配置。

    /// 校验并设置程序提供的文本，同步更新回滚基准与选区。
    ///
    /// 每次成功设值都视为配置一份新内容，不继承上一份内容的结束编辑回滚值。
    /// 若新内容是 `-` 等未完成草稿，结束编辑失败时回到空文本。
    ///
    /// - Parameters:
    ///   - text: 新文本。
    ///   - selection: 以 UTF-16 为单位的选区，默认放在文本末尾。
    ///   - notifyChange: 是否交付变化回调。false 也会同步内部基准，避免下次重复交付。
    /// - Returns: 是否接受本次设值。控件已释放、正在应用其他变更、候选输入中或规则拒绝时返回 false。
    @discardableResult
    public func setText(_ text: String, selection: NSRange? = nil, notifyChange: Bool = true) -> Bool {
        guard !isApplyingChange, let input = textInput, input.markedTextRange == nil else { return false }
        let snapshot = Snapshot(text: text, selection: selection ?? NSRange(location: text.utf16.count, length: 0))
        let accepted: Snapshot
        switch policy.normalize(text: text, selection: snapshot.selection) {
        case .allow:
            accepted = snapshot
        case .replace(let text, let selection):
            accepted = Snapshot(text: text, selection: selection)
        case .reject(let reason):
            onRejection?(reason)
            return false
        }
        completedSnapshot = Snapshot(text: "", selection: NSRange(location: 0, length: 0))
        accept(accepted, notifyChange: notifyChange)
        return true
    }
}

private extension MKTextInputBehavior {
    struct Snapshot {
        let text: String
        let selection: NSRange
    }

    var textInput: (any UITextInput)? {
        if let textField { return textField }
        return textView
    }

    var currentSnapshot: Snapshot? {
        if let textField { return Self.snapshot(text: textField.text ?? "", input: textField) }
        if let textView { return Self.snapshot(text: textView.text ?? "", input: textView) }
        return nil
    }

    var preservesSecureText: Bool {
        secureTextEntryHandling == .preserveExistingText
        && (textField?.isSecureTextEntry == true || textView?.isSecureTextEntry == true)
    }

    static func isValid(_ range: NSRange, in text: String) -> Bool {
        let count = text.utf16.count
        guard range.location >= 0, range.length >= 0, range.location <= count,
              range.length <= count - range.location else { return false }
        for offset in [range.location, range.location + range.length] where offset > 0 && offset < count {
            let index = text.utf16.index(text.utf16.startIndex, offsetBy: offset)
            if (0xDC00...0xDFFF).contains(text.utf16[index]) { return false }
        }
        return Range(range, in: text) != nil
    }

    /// Swift String 的规范等价比较不能用于跟踪 UTF-16 选区对应的实际内容。
    static func hasSameText(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf16.elementsEqual(rhs.utf16)
    }

    static func snapshot(text: String, input: any UITextInput) -> Snapshot {
        let end = NSRange(location: text.utf16.count, length: 0)
        guard let selected = input.selectedTextRange else { return Snapshot(text: text, selection: end) }
        let location = input.offset(from: input.beginningOfDocument, to: selected.start)
        let upperBound = input.offset(from: input.beginningOfDocument, to: selected.end)
        guard location >= 0, upperBound >= location else { return Snapshot(text: text, selection: end) }
        let range = NSRange(location: location, length: upperBound - location)
        return Snapshot(text: text, selection: isValid(range, in: text) ? range : end)
    }

    func rememberSelection(_ snapshot: Snapshot) {
        if Self.hasSameText(snapshot.text, stableSnapshot.text) { stableSnapshot = snapshot }
        if Self.hasSameText(snapshot.text, completedSnapshot.text) { completedSnapshot = snapshot }
    }

    func finishCompositionIfNeeded() {
        if wasComposing { textDidChange() }
    }

    @discardableResult
    func resolve(_ snapshot: Snapshot, phase: MKTextInputPolicy.Phase, rollback: Snapshot) -> Bool {
        switch policy.normalize(text: snapshot.text, selection: snapshot.selection, phase: phase) {
        case .allow:
            accept(snapshot, notifyChange: true)
            return true
        case .replace(let text, let selection):
            accept(Snapshot(text: text, selection: selection), notifyChange: true)
            return true
        case .reject(let reason):
            apply(rollback)
            stableSnapshot = rollback
            wasComposing = false
            report(rollback.text, notifyChange: true)
            onRejection?(reason)
            return false
        }
    }

    func accept(_ snapshot: Snapshot, notifyChange: Bool) {
        apply(snapshot)
        stableSnapshot = snapshot
        // 未完成的 '-' 等保留在编辑状态；结束编辑失败时回到最近的完整内容。
        switch policy.normalize(text: snapshot.text, selection: snapshot.selection, phase: .endEditing) {
        case .allow:
            completedSnapshot = snapshot
        case .replace(let text, let selection):
            completedSnapshot = Snapshot(text: text, selection: selection)
        case .reject:
            break
        }
        report(snapshot.text, notifyChange: notifyChange)
    }

    func apply(_ snapshot: Snapshot) {
        guard let input = textInput else { return }
        isApplyingChange = true
        defer { isApplyingChange = false }
        if let textField, !Self.hasSameText(textField.text ?? "", snapshot.text) { textField.text = snapshot.text }
        if let textView, !Self.hasSameText(textView.text ?? "", snapshot.text) { textView.text = snapshot.text }
        let range = Self.isValid(snapshot.selection, in: snapshot.text)
            ? snapshot.selection : NSRange(location: snapshot.text.utf16.count, length: 0)
        guard Self.snapshot(text: snapshot.text, input: input).selection != range else { return }
        if let start = input.position(from: input.beginningOfDocument, offset: range.location),
           let end = input.position(from: start, offset: range.length),
           let selection = input.textRange(from: start, to: end) {
            input.selectedTextRange = selection
        }
    }

    func report(_ text: String, notifyChange: Bool) {
        guard !Self.hasSameText(text, lastReportedText) else { return }
        lastReportedText = text
        if notifyChange { onTextChange?(text) }
    }
}
