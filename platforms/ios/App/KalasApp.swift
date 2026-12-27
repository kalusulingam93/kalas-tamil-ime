import SwiftUI

@main
struct KalasApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                SetupView().tabItem { Label("அமைப்பு", systemImage: "gearshape") }
                WritingView().tabItem { Label("எழுத", systemImage: "square.and.pencil") }
            }
        }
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
                step("1", "கீழே உள்ள நீலப் பொத்தானை அழுத்தவும். Settings திறக்கும்.")
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Text("Settings திறக்கவும்").font(.title3.bold()).padding(.horizontal, 20).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("settings")
                step("2", "Apps பட்டியல் வந்தால் Kalas_Tamil (OT) தொடவும். பிறகு Keyboards தொட்டு, Kalas_Tamil (OT) என்பதை இயக்கவும். முடிந்ததும் இந்த app-க்குத் திரும்பவும்.")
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
