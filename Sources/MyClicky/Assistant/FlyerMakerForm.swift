import SwiftUI

/// The "Show details" half of the Flyer Maker: headline, date and place.
struct FlyerMakerForm: View {
    @ObservedObject var model: FlyerMakerModel
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            group("Headline", icon: "textformat") {
                FlyerField(label: "Top line", text: $model.show.topLine, accent: accent)
                FlyerField(label: "Big title", text: $model.show.titleLine1, accent: accent)
                FlyerField(label: "Red title", text: $model.show.titleLine2, accent: accent)
            }
            group("When", icon: "calendar") {
                HStack {
                    Text("Date")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Text(FlyerDateText.weekday(model.show.date).capitalized)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)
                    DatePicker("", selection: $model.show.date, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }
                HStack(spacing: 8) {
                    FlyerField(label: "Show", text: $model.show.showTime, accent: accent)
                    FlyerField(label: "Doors open", text: $model.show.doorsTime, accent: accent)
                }
            }
            group("Where", icon: "mappin.and.ellipse") {
                FlyerField(label: "Venue", text: $model.show.venue, accent: accent)
                FlyerField(label: "City", text: $model.show.city, accent: accent)
            }
        }
    }

    private func group<Content: View>(_ title: String, icon: String,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: icon)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.045)))
    }
}

/// A labelled text field that lights up in the accent colour while typing.
struct FlyerField: View {
    let label: String
    @Binding var text: String
    let accent: Color
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .focused($focused)
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.3)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(focused ? accent : Color.white.opacity(0.08), lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
