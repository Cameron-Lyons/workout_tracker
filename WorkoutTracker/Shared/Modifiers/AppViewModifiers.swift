import SwiftUI

private struct AppInputFieldModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(AppColors.input.opacity(0.28))
            }
    }
}

private struct AppSectionFrameModifier: ViewModifier {
    let topPadding: CGFloat
    let bottomPadding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(.top, topPadding)
            .padding(.bottom, bottomPadding)
    }
}

extension View {
    func appSurface(
        cornerRadius _: CGFloat = AppCardMetrics.compactCornerRadius,
        shadow _: Bool = false,
        tone _: AppToneStyle? = nil
    ) -> some View {
        self
    }

    func appSectionFrame(
        tone _: AppToneStyle? = nil,
        topPadding: CGFloat = 14,
        bottomPadding: CGFloat = 6
    ) -> some View {
        modifier(AppSectionFrameModifier(topPadding: topPadding, bottomPadding: bottomPadding))
    }

    func appFeatureSurface(tone _: AppToneStyle? = nil) -> some View {
        self.padding(AppCardMetrics.featurePadding)
    }

    func appInputField() -> some View {
        modifier(AppInputFieldModifier())
    }

    func appInsetCard(
        cornerRadius _: CGFloat = 10,
        fillOpacity _: Double = 0.85,
        borderOpacity _: Double = 0.55,
        fill _: Color? = nil,
        border _: Color? = nil
    ) -> some View {
        self
    }

    func appInsetContentCard(
        padding: CGFloat = AppCardMetrics.insetPadding,
        cornerRadius _: CGFloat = AppCardMetrics.insetCornerRadius,
        fillOpacity _: Double = 0.8,
        borderOpacity _: Double = 0.68,
        fill _: Color? = nil,
        border _: Color? = nil
    ) -> some View {
        self.padding(padding)
    }

    func appPrimaryActionButton(tone: AppToneStyle, controlSize: ControlSize = .large) -> some View {
        self
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.roundedRectangle(radius: controlSize == .large ? 12 : 10))
            .controlSize(controlSize)
            .tint(tone.accent)
    }

    func appSecondaryActionButton(tone: AppToneStyle, controlSize: ControlSize = .regular) -> some View {
        self
            .buttonStyle(.glass(.regular.tint(tone.glassTint).interactive()))
            .buttonBorderShape(.roundedRectangle(radius: controlSize == .large ? 12 : 10))
            .controlSize(controlSize)
            .tint(tone.accent)
    }
}
