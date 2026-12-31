// HomeView.swift — First tab: the barcode camera above, the history below

import SwiftUI

enum ScanRoute: Hashable {
    case product, history
}

/// The controls over a camera: who to check for, and the flashlight.
struct CameraTopBar: View {
    let profileStore: ProfileStore
    let t: Labels
    @Binding var torchOn: Bool
    let onChoosePeople: () -> Void

    var body: some View {
        HStack {
            ChoosePeopleButton(profileStore: profileStore, t: t, action: onChoosePeople)
            Spacer()
            Button { torchOn.toggle() } label: {
                Image(systemName: torchOn ? "bolt.fill" : "bolt.slash.fill")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .overCamera()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(t.torch)
            .accessibilityValue(t.onOff(torchOn))
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

struct HomeView: View {
    let profileStore: ProfileStore
    let history: ScanHistoryStore
    let flow: ScanFlow
    let t: Labels
    /// False when another tab is on screen.
    let isSelected: Bool
    @Binding var path: [ScanRoute]
    let onPhotographLabel: () -> Void
    let onOpenFamily: () -> Void

    @State private var torchOn = false
    @State private var choosingPeople = false
    @State private var verdicts = VerdictCache()
    @Environment(\.scenePhase) private var scenePhase

    private var isScanning: Bool {
        isSelected && path.isEmpty && !choosingPeople && scenePhase == .active
    }

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { area in
                VStack(spacing: -28) {
                    cameraHalf
                        .frame(height: area.size.height * 0.5)
                    historyHalf
                }
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ScanRoute.self) { route in
                switch route {
                case .product:
                    ProductView(flow: flow, profileStore: profileStore, t: t,
                                onScan: { path = [] }, onPhotographLabel: onPhotographLabel, onOpenFamily: onOpenFamily)
                case .history:
                    HistoryView(profileStore: profileStore, history: history, t: t) { scan in
                        flow.open(scan)
                        path.append(.product)
                    }
                }
            }
        }
        .sheet(isPresented: $choosingPeople) {
            ChoosePeopleSheet(profileStore: profileStore, t: t)
        }
        .onChange(of: isScanning) { _, scanning in
            if scanning { history.removeOldScans() } else { torchOn = false }
        }
    }

    // MARK: - Camera

    private var cameraHalf: some View {
        VStack {
            CameraTopBar(profileStore: profileStore, t: t, torchOn: $torchOn) { choosingPeople = true }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background {
            CameraAccess(t: t) {
                BarcodeCamera(isActive: isScanning, torchOn: torchOn) { barcode in
                    flow.scan(barcode)
                    path = [.product]
                }
                .overlay(alignment: .bottom) {
                    VStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(.white, lineWidth: 3)
                            .frame(maxWidth: 260, maxHeight: 150)
                        Text(t.aimBarcode)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .overCamera()
                    }
                    .padding(.top, 112)
                    .padding(.bottom, 40)
                    .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: - History

    private var historyHalf: some View {
        VStack(spacing: 0) {
            HStack {
                Text(t.history)
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !history.scans.isEmpty {
                    Button(t.seeAll) { path.append(.history) }
                        .fontWeight(.semibold)
                        .frame(minHeight: 44)
                }
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 20)
            .padding(.top, 8)

            if history.scans.isEmpty {
                ScrollView {
                    VStack(spacing: 4) {
                        Text(t.historyEmpty)
                            .fontWeight(.semibold)
                        Text(t.historyEmptyText)
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .card(padding: 24)
                    .padding(.horizontal, 16)
                }
            } else {
                List {
                    ForEach(history.scans.prefix(20)) { scan in
                        HistoryRow(scan: scan, verdict: verdicts.verdict(for: scan, profiles: profileStore.checkedProfiles), t: t) {
                            flow.open(scan)
                            path.append(.product)
                        }
                        .swipeActions {
                            Button(t.delete, role: .destructive) { history.remove(id: scan.id) }
                        }
                    }
                }
                .contentMargins(.top, 0, for: .scrollContent)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                .fill(Theme.background)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
