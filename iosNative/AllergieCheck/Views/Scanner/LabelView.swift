// LabelView.swift — Second tab: a photo of the ingredient list

import SwiftUI

/// Camera with a frame and a button to take the photo.
struct LabelCamera: View {
    let t: Labels
    let isActive: Bool
    let torchOn: Bool
    let onPhoto: (UIImage) -> Void

    @State private var shutter = Shutter()

    var body: some View {
        CameraAccess(t: t) {
            ZStack(alignment: .bottom) {
                PhotoCamera(isActive: isActive, torchOn: torchOn, shutter: shutter, onPhoto: onPhoto)
                    .ignoresSafeArea()
                VStack(spacing: 14) {
                    Text(t.aimLabel)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .overCamera()
                    Button { shutter.press() } label: {
                        Label(t.takePhoto, systemImage: "doc.text.viewfinder")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 24)
                            .frame(minHeight: 54)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 20)
            }
        }
    }
}

struct LabelView: View {
    let profileStore: ProfileStore
    let flow: ScanFlow
    let t: Labels
    let isSelected: Bool
    @Binding var path: [ScanRoute]
    let onScan: () -> Void
    let onOpenFamily: () -> Void

    @State private var torchOn = false
    @State private var choosingPeople = false
    @Environment(\.scenePhase) private var scenePhase

    private var isActive: Bool {
        isSelected && path.isEmpty && !choosingPeople && scenePhase == .active
    }

    var body: some View {
        NavigationStack(path: $path) {
            LabelCamera(t: t, isActive: isActive, torchOn: torchOn) { photo in
                flow.read(photo)
                path = [.product]
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .overlay(alignment: .top) {
                CameraTopBar(profileStore: profileStore, t: t, torchOn: $torchOn) { choosingPeople = true }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ScanRoute.self) { _ in
                ProductView(flow: flow, profileStore: profileStore, t: t,
                            onScan: onScan, onPhotographLabel: { path = [] }, onOpenFamily: onOpenFamily)
            }
        }
        .sheet(isPresented: $choosingPeople) {
            ChoosePeopleSheet(profileStore: profileStore, t: t)
        }
        .onChange(of: isActive) { _, active in
            if !active { torchOn = false }
        }
    }
}
