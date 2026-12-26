import SwiftUI

@main
struct KalasApp: App {
    var body: some Scene {
        WindowGroup { SetupView() }
    }
}

/// The steps Apple requires from the user before a keyboard can be used.
struct SetupView: View {
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Kalas_Tamil (OT)").font(.largeTitle.bold())
                Text("தமிழ் பழைய தட்டச்சு").font(.title2).foregroundColor(.secondary)
                step("1", "Settings > General > Keyboard > Keyboards திறக்கவும்.")
                step("2", "Add New Keyboard... அழுத்தி, Kalas_Tamil (OT) தேர்ந்தெடுக்கவும்.")
                step("3", "கீழே உள்ள பெட்டியைத் தொட்டு, 🌐 பொத்தானை அழுத்தி இந்த கீபோர்டுக்கு மாறவும்.")
                Text("இங்கே தட்டச்சு செய்து பாருங்கள்:").font(.headline)
                TextEditor(text: $text)
                    .font(.title)
                    .frame(height: 130)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary))
                    .accessibilityIdentifier("field")
                Text("இந்த கீபோர்டு இணையத்தைப் பயன்படுத்தாது, நீங்கள் தட்டச்சு செய்வதைச் சேமிக்காது. Allow Full Access தேவையில்லை.")
                    .font(.footnote).foregroundColor(.secondary)
            }
            .padding(24)
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func step(_ number: String, _ body: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number).font(.title2.bold())
            Text(body).font(.title3)
        }
    }
}
