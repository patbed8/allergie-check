// FamilyView.swift — Third tab: the people, and the foods each of them avoids

import PhotosUI
import SwiftUI

struct FamilyView: View {
    let profileStore: ProfileStore
    let t: Labels
    @Binding var path: [String]

    @State private var choosingPeople = false
    @State private var showingSettings = false
    @State private var addingPerson = false
    @State private var newName = ""

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(Array(profileStore.profiles.enumerated()), id: \.element.id) { index, profile in
                        NavigationLink(value: profile.id) {
                            PersonCard(profile: profile, index: index, t: t)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        newName = ""
                        addingPerson = true
                    } label: {
                        Label(t.addPerson, systemImage: "plus")
                    }
                    .buttonStyle(.second)
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle(t.family)
            .toolbar {
                ChoosePeopleItem(profileStore: profileStore, t: t, isOpen: $choosingPeople)
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel(t.settings)
                }
            }
            .navigationDestination(for: String.self) { id in
                PersonView(id: id, profileStore: profileStore, t: t)
            }
        }
        .sheet(isPresented: $showingSettings) { SettingsSheet(t: t) }
        .alert(t.addPerson, isPresented: $addingPerson) {
            TextField(t.firstName, text: $newName)
                .textInputAutocapitalization(.words)
            Button(t.cancel, role: .cancel) {}
            Button(t.next) {
                if let id = profileStore.addProfile(name: newName) { path = [id] }
            }
        }
    }
}

private struct PersonCard: View {
    let profile: Profile
    let index: Int
    let t: Labels

    var body: some View {
        HStack(spacing: 14) {
            Avatar(profile: profile, index: index, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(profile.name)
                    .font(.title3.bold())
                Text(t.kinds(of: profile))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                let foods = (profile.allergies + profile.intolerances).map(t.display)
                if !foods.isEmpty {
                    Text(foods.joined(separator: ", "))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 14))
                        .padding(.top, 4)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - One person

struct PersonView: View {
    let id: String
    let profileStore: ProfileStore
    let t: Labels

    @State private var choosingPeople = false
    @State private var changingPhoto = false
    @State private var pickingPhoto = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var photoFailed = false
    @State private var addingFood = false
    @State private var shownFood: ShownFood?
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmingDeletion = false
    @Environment(\.dismiss) private var dismiss

    private struct ShownFood: Identifiable {
        let name: String
        let isIntolerance: Bool
        var id: String { (isIntolerance ? "i-" : "a-") + name }
    }

    var body: some View {
        if let index = profileStore.profiles.firstIndex(where: { $0.id == id }) {
            page(profileStore.profiles[index], index: index)
        } else {
            // Deleted here or on another device
            Theme.background
                .ignoresSafeArea()
                .onAppear { dismiss() }
        }
    }

    private func page(_ profile: Profile, index: Int) -> some View {
        let foods = profile.allergies.map { ShownFood(name: $0, isIntolerance: false) }
            + profile.intolerances.map { ShownFood(name: $0, isIntolerance: true) }

        let hasPhoto = PhotoStore.shared.photo(of: id) != nil

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 8) {
                    Avatar(profile: profile, index: index, size: 84)
                    Text(profile.name)
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Button(hasPhoto ? t.changePhoto : t.addPhoto) {
                        if hasPhoto { changingPhoto = true } else { pickingPhoto = true }
                    }
                    .fontWeight(.semibold)
                    .frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity)

                Toggle(isOn: Binding(get: { profile.alertTraces },
                                     set: { profileStore.setAlertTraces($0, profileId: id) })) {
                    Text(t.tracesToggle)
                    Text(t.tracesNote)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                .card()

                VStack(alignment: .leading, spacing: 8) {
                    Text(t.toWatch)
                        .font(.title3.bold())
                        .padding(.leading, 4)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        if foods.isEmpty {
                            Text(t.noFood)
                                .foregroundStyle(Theme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                        }
                        ForEach(foods) { food in
                            if food.id != foods.first?.id { Divider().padding(.leading, 16) }
                            foodRow(food, of: profile)
                        }
                    }
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 24))
                }

                Button { addingFood = true } label: { Label(t.addFood, systemImage: "plus") }
                    .buttonStyle(.main)

                if profileStore.profiles.count > 1 {
                    Button(t.deletePerson, role: .destructive) { confirmingDeletion = true }
                        .foregroundStyle(Theme.red)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(16)
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ChoosePeopleItem(profileStore: profileStore, t: t, isOpen: $choosingPeople)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newName = profile.name
                    renaming = true
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityLabel(t.rename)
            }
        }
        .confirmationDialog(t.changePhoto, isPresented: $changingPhoto, titleVisibility: .hidden) {
            Button(t.choosePhoto) { pickingPhoto = true }
            Button(t.removePhoto, role: .destructive) { PhotoStore.shared.remove(id) }
            Button(t.cancel, role: .cancel) {}
        }
        // The system shows the pictures: the app only receives the chosen one, without asking for access
        .photosPicker(isPresented: $pickingPhoto, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            pickedPhoto = nil
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                photoFailed = !(data.map { PhotoStore.shared.save($0, for: id) } ?? false)
            }
        }
        .alert(t.photoFailed, isPresented: $photoFailed) {
            Button(t.close, role: .cancel) {}
        }
        .alert(t.rename, isPresented: $renaming) {
            TextField(t.firstName, text: $newName)
                .textInputAutocapitalization(.words)
            Button(t.cancel, role: .cancel) {}
            Button(t.save) { profileStore.updateProfileName(id: id, name: newName) }
        }
        .alert(t.deletePerson, isPresented: $confirmingDeletion) {
            Button(t.cancel, role: .cancel) {}
            Button(t.delete, role: .destructive) {
                profileStore.removeProfile(id: id)
            }
        } message: {
            Text(t.deletePersonText(profile.name))
        }
        .sheet(isPresented: $addingFood) {
            AddFoodSheet(id: id, profileStore: profileStore, t: t)
        }
        .sheet(item: $shownFood) { food in
            NamesSheet(allergen: food.name, profile: profile, profileStore: profileStore, t: t) {
                profileStore.removeFood(food.name, isIntolerance: food.isIntolerance, profileId: id)
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func foodRow(_ food: ShownFood, of profile: Profile) -> some View {
        Button { shownFood = food } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.display(food.name))
                        .fontWeight(.semibold)
                    Text(food.isIntolerance ? t.intolerance : t.allergy)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                    // Tells when only the word itself is detected
                    if profile.source(for: food.name) == .none && profile.customTerms(for: food.name).isEmpty {
                        Text(t.namesUnknownShort)
                            .font(.footnote)
                            .foregroundStyle(Theme.orange)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Settings

private struct SettingsSheet: View {
    let t: Labels
    @AppStorage(AppLanguage.storageKey) private var language = ""
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(t.language) {
                    Picker(t.language, selection: $language) {
                        Text(t.languageOfPhone).tag("")
                        Text(verbatim: "Français").tag(AppLanguage.fr.rawValue)
                        Text(verbatim: "English").tag(AppLanguage.en.rawValue)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Text(t.sources)
                    Text(t.version(version))
                }
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
            }
            .navigationTitle(t.settings)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.done) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
