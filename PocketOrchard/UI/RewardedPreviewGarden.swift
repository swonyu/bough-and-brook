import SwiftUI

#if DEBUG
/// This screen is reachable only with the explicit Debug preview argument.
/// It never represents an actual advertisement or a regional consent form.
struct RewardedPreviewGarden: View {
    @ObservedObject var preview: RewardedPreviewStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("A little extra blossom")
                    .font(.system(.title, design: .serif, weight: .bold))
                Text("Optional reward: a blossom frame around your current garden. It lasts until you start another garden or close the app.")
                Text("All levels, hints, undo and harvests stay available without this reward.")
                    .foregroundStyle(Garden.muted)
                Text("LOCAL PREVIEW · NO ADS OR NETWORK")
                    .font(.headline).accessibilityIdentifier("rewarded-mock-notice")

                VStack(alignment: .leading, spacing: 12) {
                    Text("Preview controls").font(.headline)
                    Text("These controls simulate privacy and availability for testing. They do not collect consent or decide an audience.")
                        .font(.subheadline)
                    let permissionLayout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                        : AnyLayout(HStackLayout(spacing: 12))
                    permissionLayout {
                        Button("Refresh mock permission") { preview.refreshMockPermission() }
                            .frame(minHeight: 44).accessibilityIdentifier("rewarded-allow")
                        Button("Withdraw") { preview.withdrawPermission() }
                            .frame(minHeight: 44).accessibilityIdentifier("rewarded-withdraw")
                    }
                    Picker("Simulated availability", selection: Binding(
                        get: { preview.availability },
                        set: { preview.setAvailability($0) }
                    )) {
                        Text("Available").tag(MockRewardedBonusProvider.Availability.available)
                        Text("Offline").tag(MockRewardedBonusProvider.Availability.offline)
                        Text("No fill").tag(MockRewardedBonusProvider.Availability.noFill)
                        Text("Load failure").tag(MockRewardedBonusProvider.Availability.loadFailure)
                        Text("Presentation failure").tag(MockRewardedBonusProvider.Availability.presentationFailure)
                    }.pickerStyle(.menu).accessibilityIdentifier("rewarded-availability")
                }.gardenCard()

                Text(preview.status).font(.body).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("rewarded-status")
                if preview.hasBlossomFrame {
                    Text("Blossom frame earned")
                        .font(.headline).accessibilityIdentifier("rewarded-earned")
                }
                if preview.presentationToken != nil {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("This is a local simulation.").font(.headline)
                        Text("Finish the preview to simulate the provider’s earned callback, or close it without a reward.")
                        HStack {
                            OrchardGlyph(kind: .flower, ripe: true).frame(width: 44, height: 44)
                            Text("Blossom frame").font(.title3)
                        }.accessibilityElement(children: .combine)
                        Button("Finish local preview") { preview.finishPreview() }
                            .buttonStyle(GardenButtonStyle()).accessibilityIdentifier("rewarded-finish")
                        Button("Close without reward") { preview.closePreview() }
                            .buttonStyle(GardenButtonStyle(filled: false)).accessibilityIdentifier("rewarded-cancel")
                    }.gardenCard()
                } else {
                    Button("Preview optional reward") { preview.request() }
                        .buttonStyle(GardenButtonStyle())
                        .disabled(!preview.canRequest)
                        .accessibilityIdentifier("rewarded-request")
                }
                Button("Return to settings") { preview.cancel(); dismiss() }
                    .frame(minHeight: 44).accessibilityIdentifier("rewarded-close")
            }.padding(24).frame(maxWidth: 580).frame(maxWidth: .infinity)
        }
        .background(Garden.cream).foregroundStyle(Garden.ink)
        .navigationTitle("Reward preview").navigationBarTitleDisplayMode(.inline)
        .onDisappear { preview.cancel() }
    }
}

private struct RewardedGardenDecoration: ViewModifier {
    @ObservedObject var preview: RewardedPreviewStore

    func body(content: Content) -> some View {
        content.overlay {
            if preview.hasBlossomFrame {
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(Garden.coral.opacity(0.35), lineWidth: 1.5)
                        .padding(2)
                    Canvas { context, size in
                        // Small original blossoms stay within the board's existing
                        // outer soil margin, clear of the playable square interiors.
                        let fractions: [CGFloat] = [0.25, 0.5, 0.75]
                        let centers = fractions.flatMap { fraction in [
                            CGPoint(x: size.width * fraction, y: 5),
                            CGPoint(x: size.width * fraction, y: size.height - 5),
                            CGPoint(x: 5, y: size.height * fraction),
                            CGPoint(x: size.width - 5, y: size.height * fraction)
                        ] }
                        for center in centers {
                            for offset in [CGPoint(x: -1.6, y: 0), CGPoint(x: 1.6, y: 0),
                                           CGPoint(x: 0, y: -1.6), CGPoint(x: 0, y: 1.6)] {
                                let petal = CGRect(x: center.x + offset.x - 1.4,
                                                   y: center.y + offset.y - 1.4, width: 2.8, height: 2.8)
                                context.fill(Path(ellipseIn: petal), with: .color(Garden.coral.opacity(0.8)))
                            }
                            context.fill(Path(ellipseIn: CGRect(x: center.x - 0.9, y: center.y - 0.9,
                                                                 width: 1.8, height: 1.8)), with: .color(Garden.paper))
                        }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
#endif

extension View {
    @ViewBuilder func rewardedGardenDecoration(_ store: OrchardStore) -> some View {
        #if DEBUG
        modifier(RewardedGardenDecoration(preview: store.rewardedPreview))
        #else
        self
        #endif
    }
}
