import AppKit
import SwiftUI

struct ReviewTextEditor: View {
  let title: String
  @Binding var text: String
  var height: CGFloat = 106
  @FocusState private var focused: Bool

  static let typeface =
    NSFont(name: "JetBrainsMonoNL-Regular", size: NSFont.systemFontSize)
    ?? NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)

  var body: some View {
    TextEditor(text: $text)
      .font(Font(Self.typeface))
      .autocorrectionDisabled()
      .scrollContentBackground(.hidden)
      .focused($focused)
      .accessibilityLabel(title)
      .frame(height: height)
      .padding(.vertical, 6)
      .padding(.horizontal, 3)
      .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
      .overlay {
        RoundedRectangle(cornerRadius: 6)
          .strokeBorder(
            focused ? Color.accentColor : Color(nsColor: .separatorColor),
            lineWidth: focused ? 2 : 1
          )
          .allowsHitTesting(false)
      }
  }
}
