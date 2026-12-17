import MKTextInput
import UIKit

@main
final class MKAppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = MKSceneDelegate.self
        return configuration
    }
}

final class MKSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UINavigationController(rootViewController: MKTextInputExample())
        window.tintColor = .systemIndigo
        window.makeKeyAndVisible()
        self.window = window
    }
}

// MARK: - MKTextInput 使用示例

final class MKTextInputExample: UIViewController, UITextFieldDelegate, UITextViewDelegate {
    private let amount = UITextField()
    private let note = UITextView()
    private let status = UILabel()
    private lazy var price = MKTextInputBehavior(textField: amount, policy: .init(
        maximumLength: 10, content: .decimal(maximumFractionDigits: 2)))
    private lazy var message = MKTextInputBehavior(textView: note, policy: .init(
        maximumLength: 12, lineBreaks: .replaceWithSpace))

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "账单备注"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "回填", primaryAction: UIAction { [weak self] _ in
            _ = self?.price.setText("38.50")
            _ = self?.message.setText("周末的咖啡 ☕️")
        })
        amount.keyboardType = .decimalPad
        amount.placeholder = "金额，最多两位小数"
        amount.borderStyle = .roundedRect
        amount.delegate = self
        amount.accessibilityLabel = "金额"
        amount.addTarget(self, action: #selector(changed), for: .editingChanged)
        note.delegate = self
        note.accessibilityLabel = "备注"
        note.layer.cornerRadius = 12
        note.backgroundColor = .secondarySystemBackground
        note.heightAnchor.constraint(equalToConstant: 108).isActive = true
        note.font = .preferredFont(forTextStyle: .body)
        status.text = "下方输入备注，最多 12 个字符"
        status.numberOfLines = 0
        price.onRejection = { [weak self] reason in self?.status.text = "金额未接受：\(reason)" }
        price.onTextChange = { [weak self] text in self?.status.text = "金额：\(text)" }
        message.onRejection = { [weak self] reason in self?.status.text = "备注未接受：\(reason)" }
        message.onTextChange = { [weak self] text in self?.status.text = "备注：\(text.count)/12" }
        let done = UIButton(type: .system)
        done.configuration = .tinted()
        done.setTitle("结束编辑", for: .normal)
        done.addAction(UIAction { [weak self] _ in self?.view.endEditing(true) }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [amount, status, note, done])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor)
        ])
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        price.shouldChangeText(in: range, replacementText: string)
    }
    @objc private func changed() { price.textDidChange() }
    func textFieldDidChangeSelection(_ textField: UITextField) { price.selectionDidChange() }
    func textFieldDidEndEditing(_ textField: UITextField) { _ = price.textDidEndEditing() }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange,
                  replacementText text: String) -> Bool {
        message.shouldChangeText(in: range, replacementText: text)
    }
    func textViewDidChange(_ textView: UITextView) { message.textDidChange() }
    func textViewDidChangeSelection(_ textView: UITextView) { message.selectionDidChange() }
    func textViewDidEndEditing(_ textView: UITextView) { _ = message.textDidEndEditing() }
}
