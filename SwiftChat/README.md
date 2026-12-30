# Makima for iOS

The SwiftUI app of [Makima](../README.md). It is a modified derivative of [SwiftChat](https://github.com/sachaservan/SwiftChat) by Sacha Servan-Schreiber and talks to a Makima gateway over an API shaped like OpenAI's Responses API.

## Run it

1. Open `SwiftChat.xcodeproj` with Xcode 27 and let the Swift packages resolve.
2. Choose your development team for the `SwiftChat` and `MakimaCallActivity` targets.
3. Run the `SwiftChat` scheme. The app targets iOS 26.6.
4. On first launch, enter the gateway's domain without `https://` and its token. The token is stored in the Keychain.

## Where things are

| Path | Contents |
| --- | --- |
| `SwiftChat/Config` | Gateway address, settings and the model catalog |
| `SwiftChat/ViewModels/ChatViewModel.swift` | Chats, streaming and slash command actions |
| `SwiftChat/Views/MessageInputView.swift` | Input bar: attachments, dictation, call and send |
| `SwiftChat/Views/CameraSheet.swift` | Camera in a bottom sheet. It crops the photo to what the preview shows |
| `SwiftChat/Views/SlashCommands.swift` | Slash commands, their list and the `/btw` card |
| `SwiftChat/Views/VoiceCallView.swift` | Call screen |
| `SwiftChat/Views/AsciiPortrait.swift` | Portrait drawn with characters from `makima-portrait.txt` |
| `SwiftChat/Views/AsciiWaves.swift`, `AuroraGlow.swift` | Waves and light behind the call |
| `SwiftChat/Views/ChartBlockView.swift` | Native charts |
| `SwiftChat/Services/ResponseWatcher.swift` | Background downloads that end when an answer or a notice is ready |
| `SwiftChat/Services/Inbox.swift` | Approvals, alerts and task results |
| `SwiftChat/Services/PhoneCalendar.swift`, `Views/CalendarBlockView.swift` | Events and reminders from `calendar` blocks |
| `SwiftChat/Views/PDFBlockView.swift` | PDFs from `pdf` blocks, opened with Quick Look |
| `SwiftChat/Views/ApprovalCard.swift` | Approval request while the app is open |
| `SwiftChat/Views/StrictModeToggle.swift` | Strict mode switch. The server keeps the value |
| `SwiftChat/Services` | Calls, speech, transcription, history and response recovery |
| `MakimaCallActivity` | Live Activities for calls, work in progress and approvals |
| `MakimaCallShared` | State and button actions shared by the app and the Live Activities |
| `Vendor/ThinkingOrbsKit` | Local package with the thinking animation |

### From a message to the screen

```mermaid
flowchart TD
    Input["MessageInputView"] --> VM["ChatViewModel"]
    VM -->|"streams"| Gateway
    Gateway --> VM --> Messages["MessageView"]
    Messages --> Charts["ChartBlockView"]
    Messages --> Card["CalendarBlockView"]
    Messages --> PDF["PDFBlockView"]
    VM --> Calendar["PhoneCalendar<br>saves once"]
    Gateway -->|"app closed"| Watcher["ResponseWatcher"]
    Watcher -->|"answers"| VM
    Watcher -->|"approvals, alerts, tasks"| Inbox
    Inbox --> Approval["ApprovalCard and<br>Live Activity"]
    Inbox -->|"new chats"| VM
```

## Good to know

- `makima-portrait.txt` starts with its columns and rows. Each following line is one row of a frame, where a space is dark and `1` to `5` are larger and larger dots. It plays at 25 frames per second.
- iOS does not animate Live Activities continuously, so the characters behind the call notification only change with the call's state.
- iOS opens a Live Activity only while the app is on screen, or by push. That is why the app opens "Makima está trabajando" when you leave with an answer on its way: an approval can then take it over. Otherwise it arrives as a normal notification with the same two buttons.
- The server builds the fields of `MakimaWorkAttributes` by name to open it by push. Rename them on both sides.
- An event is saved only when its answer arrives, once. In old chats the card shows a button instead.
- To add a slash command, add a case to `SlashCommand` and handle it in `MessageInputView.run`.

## Dependencies

| Package | Purpose |
| --- | --- |
| [OpenAI](https://github.com/tinfoilsh/openai-swift-fork) | Responses API client with streaming |
| [Textual](https://github.com/tinfoilsh/textual) | Markdown rendering |
| [SwiftMath](https://github.com/mgriebling/SwiftMath) | LaTeX rendering |
| SafeSFSymbols | SF Symbols by name |
| ThinkingOrbsKit | Thinking animation, included in `Vendor` |

See the [main README](../README.md#license) for licensing.
