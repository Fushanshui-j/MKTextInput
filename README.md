# MKTextInput

输入规则与 UIKit 编辑行为。支持 iOS 16 及以上，Swift Package 使用 Swift 工具链 6.2 及以上。

## 集成

### Swift Package Manager

在 Xcode 的 Add Package Dependencies 中输入 `https://github.com/Fushanshui-j/MKTextInput.git`，选择分支 `master`，将 `MKTextInput` 添加到 App Target。手写 Package.swift 时，分别加入以下两项。

```swift
// Package.dependencies
.package(url: "https://github.com/Fushanshui-j/MKTextInput.git", branch: "master")

// target.dependencies
.product(name: "MKTextInput", package: "MKTextInput")
```

### CocoaPods

```ruby
pod 'MKTextInput', :git => 'https://github.com/Fushanshui-j/MKTextInput.git', :branch => 'master'
```

执行 `pod install` 后打开工作区。两种方式任选其一。

## 运行示例

将 [Example/MKExample.swift](Example/MKExample.swift) 加入已有 UIKit 示例应用的 target。在 SceneDelegate 已创建 window 后、调用 makeKeyAndVisible() 前设置根控制器。

```swift
window?.rootViewController = MKTextInputExample()
```

在金额框输入 12.34，再输入第三位小数；输入 .5 后结束编辑，检查金额规范化。备注框粘贴超过 12 个字符的文字，再试中文拼音和 emoji，观察计数及光标位置。

## 先定义规则

```swift
import Foundation
import MKTextInput

let policy = MKTextInputPolicy(maximumLength: 6, overflow: .truncateInsertion)
let result = policy.evaluate(currentText: "AB", range: NSRange(location: 2, length: 0),
                             replacementText: "123456")
print(result) // 应得到 replace，完整文本为 AB1234
```

allow 允许系统继续编辑，reject(reason) 保留原文，replace(text:selection:) 交付完整文本与选区。UIKit 的 NSRange 使用 UTF-16，即便长度限制按 Character 计算也不要改用 String.count 生成光标位置。

| 需求 | 设置 |
| --- | --- |
| 只允许正整数和零 | content: .integer() |
| 金额 | content: .decimal(maximumFractionDigits: 2) |
| 昵称超长时拒绝整次输入 | maximumLength: 12, overflow: .reject |
| 服务端限制 UTF-8 字节 | maximumLength: 32, lengthMetric: .utf8 |
| 单行备注 | lineBreaks: .replaceWithSpace |

## 再连接 UIKit 事件

每个控件强持有一个 MKTextInputBehavior，初始化时传入 textField 或 textView 以及 policy。Behavior 弱引用控件，页面继续担任 delegate。完整转发见上面的 Example。

| 时机 | 调用 |
| --- | --- |
| shouldChangeCharactersIn 或 shouldChangeTextIn | 直接返回 behavior.shouldChangeText(in: range, replacementText: text) |
| editingChanged 或 textViewDidChange | behavior.textDidChange() |
| 选区变化 | behavior.selectionDidChange() |
| 编辑结束 | behavior.textDidEndEditing() |

通过 onTextChange 同步模型，通过 onRejection 显示原因。输入法有候选文本时避免自行截断。程序回填调用 setText，复用输入框切换数据时调用 configure(text:policy:)。自定义校验应允许编辑中间态且不访问 UI。

## 回填已有数据时怎么选

| 入口 | 使用时机 | 行为 |
| --- | --- | --- |
| `setText(_:selection:notifyChange:)` | 用户选择了推荐内容、粘贴或程序填入新值 | 按当前规则校验，默认通知变化 |
| `configure(text:policy:)` | 复用 cell 切换到另一条已校验的记录 | 同时替换规则、文本和回滚快照，静默写入可信值 |
| `textDidEndEditing()` | 用户离开输入框 | 执行结束编辑规则，例如将 .5 规范化为 0.5 |

```swift
import UIKit
import MKTextInput

@MainActor
func fill(_ behavior: MKTextInputBehavior) -> Bool {
    behavior.setText("12.50", notifyChange: false)
}
```

检查返回值后再更新模型。中文候选仍在组合、控件已释放或正在写回时，设值可能返回 false。不要用直接修改 `textField.text` 绕过快照。`configure` 不执行规则校验，不应用于未经验证的用户输入。

**验证选区**。设置最大长度为 6，在 AB 的 A 和 B 之间粘贴 123456，默认截断策略应保留两侧原文并得到 A1234B。再改成 `.reject`，整次粘贴应被拒绝。用 emoji 重复测试，检查光标没有落在字符内部。
