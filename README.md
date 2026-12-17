# MKTextInput

输入规则与 UIKit 编辑行为。支持 iOS 16 及以上，Swift Package 使用 Swift 工具链 6.2 及以上。

## 运行完整示例

```bash
git clone https://github.com/Fushanshui-j/MKTextInput.git
open MKTextInput/Example/MKTextInputExample.xcodeproj
```

用支持 Swift 6.2 的 Xcode 打开[示例工程](Example/MKTextInputExample.xcodeproj)，选择 **MKTextInputExample** 和 iOS 16 或更高版本的 iPhone 模拟器，按 **⌘R**。工程直接引用仓库内的组件源码。首次解析第三方依赖时需要联网，真机运行还需选择签名团队。

[查看完整示例源码](Example/Example.swift) · 集成到已有 App 时，只需参考页面和调用逻辑，保留自己项目的 App 入口。

<img src="Docs/Example.jpg" width="280" alt="MKTextInput 示例在 iPhone 模拟器中的运行效果">

### 操作步骤与预期结果

一个页面同时演示 UITextField 和 UITextView。金额和备注分别持有自己的行为对象，不共用选区或上一次合法文本。

| 输入 | 观察点 |
| --- | --- |
| 金额输入 12.34，再输入 5 | 保持最多两位小数，查看拒绝原因 |
| 备注粘贴两行文字 | 换行按策略转换为空格，计数随文本更新 |
| 输入中文拼音并选词，或粘贴含 emoji 的文本 | 对比组合输入期间和提交后的文本、选区与字符计数 |
| 点「回填」 | 两个控件分别显示 38.50 和一条咖啡备注，再编辑验证快照已更新 |
| 点「结束编辑」 | 触发结束编辑阶段，检查最终文本 |

`price` 和 `message` 是控制器的持久属性。不要在每次代理回调里新建行为对象，否则无法连续追踪同一次编辑的选区和有效快照。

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
