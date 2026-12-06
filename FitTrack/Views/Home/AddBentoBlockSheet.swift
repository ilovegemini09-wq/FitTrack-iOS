import SwiftUI
import UIKit

public struct AddBentoBlockSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedSizeByKind: [HomeBlockKind: HomeBlockSize] = [:]

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(HomeBlockKind.allCases) { kind in
                        let isAlreadyAdded = store.homeBentoItems.contains { $0.kind == kind }
                        let chosenSize = selectedSizeByKind[kind] ?? kind.defaultSize

                        HStack(spacing: 12) {
                            Image(systemName: kind.iconName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(Color(hex: kind.accentHex))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(kind.title)
                                        .font(.subheadline.weight(.semibold))
                                    if isAlreadyAdded {
                                        Text("Added")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(AppTheme.tealCyan)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(AppTheme.tealCyan.opacity(0.14))
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(kind.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            Menu {
                                ForEach(HomeBlockSize.allCases) { sizeOption in
                                    Button(sizeOption.displayName) {
                                        selectedSizeByKind[kind] = sizeOption
                                    }
                                }
                            } label: {
                                Text(chosenSize.shortCode)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(.primary)
                                    .frame(width: 28, height: 28)
                                    .background(Color.primary.opacity(0.08))
                                    .clipShape(Circle())
                            }

                            Button {
                                let generator = UIImpactFeedbackGenerator(style: .light)
                                generator.impactOccurred()
                                store.addHomeBentoBlock(kind, size: chosenSize)
                                dismiss()
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(AppTheme.electricBlue)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add \(kind.title)")
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Available Blocks")
                } footer: {
                    Text("Tap S, W, or L to pick a starting size before adding, or resize anytime in Edit Mode.")
                }

                Section {
                    Button("Reset Default Layout", role: .destructive) {
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        store.resetHomeBentoLayout()
                        dismiss()
                    }
                } footer: {
                    Text("Restores the starter Activity Ring, Volume, and Target Weight layout.")
                }
            }
            .navigationTitle("Add Bento Block")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
