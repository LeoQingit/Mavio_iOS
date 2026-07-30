import SwiftUI

struct AllClipsToolbar: View {
    enum Metrics {
        static let cancelIconSize: CGFloat = 16
        static let cancelItemSpacing: CGFloat = 4
        static let cancelButtonSize = CGSize(width: 72, height: 22)
    }

    let model: ClipsFeatureModel

    var body: some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: 12,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 12
            )
            .fill(ClipsPalette.surface)

            normalContent
                .opacity(model.isMultiSelect ? 0 : 1)
                .allowsHitTesting(!model.isMultiSelect)

            multiSelectContent
                .opacity(model.isMultiSelect ? 1 : 0)
                .allowsHitTesting(model.isMultiSelect)

            VStack {
                Spacer()
                Color.white.opacity(0.05).frame(height: 1)
            }
        }
        .frame(height: 56)
        .animation(.easeInOut(duration: 0.2), value: model.isMultiSelect)
    }

    private var normalContent: some View {
        HStack {
            Text("All clips")
                .font(MavioUI.Typography.inter(14, weight: .medium))
                .foregroundStyle(Color.white)
                .frame(height: 17)

            Spacer()

            if !model.sourceOrderedClips.isEmpty {
                Button(action: model.enterMultiSelect) {
                    HStack(spacing: 10) {
                        Image(MavioUI.Assets.iconClipSelect)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                        Text("Select")
                            .font(MavioUI.Typography.inter(12, weight: .medium))
                            .foregroundStyle(ClipsPalette.lime)
                            .frame(height: 15)
                    }
                    .frame(width: 83, height: 30)
                    .background(Color(red: 126 / 255, green: 126 / 255, blue: 126 / 255).opacity(0.15))
                    .clipShape(Capsule())
                    .overlay {
                        Capsule().strokeBorder(
                            Color(red: 216 / 255, green: 255 / 255, blue: 61 / 255).opacity(0.2),
                            lineWidth: 1
                        )
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
    }

    private var multiSelectContent: some View {
        HStack {
            Button(action: model.toggleAllSelections) {
                Text(model.areAllClipsSelected ? "Deselect all" : "Select all")
                    .font(MavioUI.Typography.inter(14, weight: .medium))
                    .foregroundStyle(Color(red: 216 / 255, green: 255 / 255, blue: 61 / 255).opacity(0.8))
                    .frame(
                        width: model.areAllClipsSelected ? 80 : 64,
                        height: 22,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: model.cancelMultiSelect) {
                HStack(spacing: Metrics.cancelItemSpacing) {
                    Image(MavioUI.Assets.iconClipCancel)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.cancelIconSize, height: Metrics.cancelIconSize)

                    Text("Cancel")
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                        .foregroundStyle(ClipsPalette.secondary)
                        .frame(height: 15)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(
                    width: Metrics.cancelButtonSize.width,
                    height: Metrics.cancelButtonSize.height,
                    alignment: .trailing
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
    }
}

struct ClipRowView: View {
    let clip: AnalysisSessionClip
    let model: ClipsFeatureModel
    let ordinalWidth: CGFloat

    private var isCurrent: Bool { model.selectedClipID == clip.id }
    private var isSelected: Bool { model.selectedClipIDs.contains(clip.id) }
    private var thumbnailLeading: CGFloat {
        12 + (model.isMultiSelect ? 26 : 0) + ordinalWidth + 8
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Button {
                model.isMultiSelect ? model.toggleSelection(clip) : model.selectClip(clip)
            } label: {
                rowVisual
            }
            .buttonStyle(.plain)

            if model.isMultiSelect {
                Button { model.presentClip(clip) } label: {
                    Color.clear
                        .frame(width: 62, height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: thumbnailLeading)
            }
        }
        .frame(height: ClipsMetrics.rowHeight)
        .clipShape(RoundedRectangle(cornerRadius: ClipsMetrics.rowRadius))
        .animation(.easeInOut(duration: 0.2), value: isCurrent)
        .animation(.easeInOut(duration: 0.2), value: isSelected)
        .animation(.easeInOut(duration: 0.2), value: model.isMultiSelect)
    }

    private var rowVisual: some View {
        HStack(spacing: 0) {
            if model.isMultiSelect {
                ZStack {
                    Image(MavioUI.Assets.iconClipSelect)
                        .resizable()
                        .scaledToFit()
                        .opacity(isSelected ? 0 : 1)
                    Image(MavioUI.Assets.iconClipSelected)
                        .resizable()
                        .scaledToFit()
                        .opacity(isSelected ? 1 : 0)
                }
                .frame(width: 18, height: 18)
                .padding(.trailing, 8)
            }

            Text(ClipsFormatting.ordinal(clip.displayOrder))
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(ordinalColor)
                .frame(width: ordinalWidth, height: 17, alignment: .trailing)

            Spacer().frame(width: 8)

            ZStack {
                LocalClipThumbnail(url: model.thumbnailURL(for: clip), contentMode: .fill)
                if model.isMultiSelect {
                    Image(MavioUI.Assets.iconClipPlay)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                }
            }
            .frame(width: 62, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Spacer().frame(width: 8)

            VStack(alignment: .leading, spacing: 12) {
                Text("Clip \(ClipsFormatting.ordinal(clip.displayOrder)) • \(ClipsFormatting.shots(clip.memberHitIDs.count))")
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline, weight: .medium))
                    .foregroundStyle(titleColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 15)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text("\(ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.start))-\(ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.end))")
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                    .foregroundStyle(ClipsPalette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 14)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(height: 37)

            Spacer().frame(width: 16)

            Text(ClipsFormatting.compactDuration(clip.sourceRange.cmTimeRange.duration))
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline))
                .foregroundStyle(ClipsPalette.secondary)
                .frame(height: 16)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.leading, 12)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(rowFill)
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(rowBorder, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }

    private var rowFill: Color {
        if model.isMultiSelect {
            return isSelected
                ? Color(red: 126 / 255, green: 126 / 255, blue: 126 / 255).opacity(0.15)
                : ClipsPalette.surface
        }
        return isCurrent
            ? Color(red: 126 / 255, green: 126 / 255, blue: 126 / 255).opacity(0.1)
            : ClipsPalette.surface
    }

    private var rowBorder: Color {
        let visible = model.isMultiSelect ? isSelected : isCurrent
        return visible
            ? Color(red: 216 / 255, green: 255 / 255, blue: 61 / 255).opacity(0.6)
            : .clear
    }

    private var ordinalColor: Color {
        !model.isMultiSelect && isCurrent ? ClipsPalette.lime : ClipsPalette.secondary
    }

    private var titleColor: Color {
        !model.isMultiSelect && isCurrent ? .white : ClipsPalette.secondary
    }
}
