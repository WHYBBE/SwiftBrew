import SwiftUI

struct OutputSheet: View {
    let output: String
    @Binding var isPresented: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(L10n.output)
                .font(.headline)
                .padding()

            Divider()

            ScrollView {
                Text(output)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack {
                Spacer()
                Button(L10n.close) { isPresented = false }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()
        }
        .frame(minWidth: 500, minHeight: 300)
    }
}
