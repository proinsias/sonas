import CoreLocation
import SwiftUI

// MARK: - SettingsView (T092)

struct SettingsView: View {
    var tasksVM: TasksViewModel
    var eventsVM: EventsViewModel
    var nowPlayingVM: NowPlayingViewModel
    var photoVM: PhotoViewModel
    /// True when shown inline in a split-view detail column (iPad / Mac) rather than as a sheet:
    /// there is nothing to dismiss, so the "Done" button is hidden.
    var embedded = false

    @State private var config = AppConfiguration.shared
    @State private var isSearchingLocation: Bool = false
    @State private var isSelectingAlbum: Bool = false
    @State private var todoistInput: String = ""
    @State private var isConnectingTodoist: Bool = false
    @State private var todoistConnectError: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // FIXIT: reading the sheet flags here is a workaround. Without it the inline iPad Settings never presented
        // the location sheet (found with UI tests on the iPad simulator, cause not found). Remove it if a later OS
        // presents the sheets without it.
        // swiftlint:disable:next redundant_discardable_let
        let _ = (isSearchingLocation, isSelectingAlbum)
        NavigationStack {
            Form {
                yourNameSection
                homeLocationSection
                googleCalendarSection
                todoistSection
                todoistProjectsSection
                SpotifySettingsSection(nowPlayingVM: nowPlayingVM)
                photoAlbumSection
                temperatureSection
                appearanceSection
                displaySection
                #if os(macOS)
                    NotificationsSettingsSection()
                #endif
                AboutSettingsSection()
            }
            // macOS defaults to the flat "columns" style, which stacks the sections with no grouping.
            .formStyle(.grouped)
            .navigationTitle("Settings")
            #if !os(macOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    #if !os(macOS)
                        ToolbarItem(placement: .topBarTrailing) {
                            if !embedded {
                                Button("Done") { dismiss() }
                                    .accessibilityInfo("Done", hint: "Close settings")
                            }
                        }
                    #endif
                }
                .task {
                    if tasksVM.isConnected, tasksVM.availableProjects.isEmpty,
                       !tasksVM.isLoadingProjects, !tasksVM.projectsLoadFailed {
                        await tasksVM.reloadProjects()
                    }
                }
                // Sheets hang off the Form inside the NavigationStack. Attached outside the stack they
                // never presented from the inline Settings on Mac.
                .sheet(isPresented: $isSearchingLocation) {
                    LocationSearchView { place in
                        config.setHome(place)
                        isSearchingLocation = false
                    }
                }
                .sheet(isPresented: $isSelectingAlbum) {
                    AlbumPickerView(photoVM: photoVM, isPresented: $isSelectingAlbum)
                }
        }
    }

    // MARK: - Your name

    private var yourNameSection: some View {
        Section {
            TextField("Your name", text: Binding(get: { config.userName }, set: { config.userName = $0 }))
                .accessibilityIdentifier("YourNameField")
        } header: {
            Text("Family")
        } footer: {
            Text("Shown next to your location in the Family panel.")
        }
    }

    // MARK: - Home Location

    private var homeLocationSection: some View {
        Section("Home Location") {
            if !config.homeLocationName.isEmpty {
                HStack {
                    Image(systemName: Icon.location)
                        .foregroundStyle(Color.accent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(config.homeLocationName)
                            .font(.body)
                        if let coord = config.homeLocation {
                            Text(String(format: "%.4f, %.4f", coord.latitude, coord.longitude))
                                .font(.caption)
                                .foregroundStyle(Color.secondaryLabel)
                        }
                    }
                    Spacer()
                    Button("Change") { isSearchingLocation = true }
                        .font(.buttonLabel)
                        .foregroundStyle(Color.accent)
                        .accessibilityInfo("Change home location", hint: "Search for a new home location")
                }
            } else {
                Button {
                    isSearchingLocation = true
                } label: {
                    Label("Set Home Location", systemImage: Icon.location)
                        .foregroundStyle(Color.accent)
                }
                .accessibilityInfo("Set Home Location", hint: "Search for your home location for weather")
            }
        }
    }

    // MARK: - Google Calendar

    private var googleCalendarSection: some View {
        Section("Google Calendar") {
            if eventsVM.isGoogleConnected {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.successGreen)
                        .accessibilityHidden(true)
                    Text("Connected")
                    Spacer()
                    Button("Disconnect") {
                        Task { await eventsVM.disconnectGoogle() }
                    }
                    .rowButtonStyle()
                    .foregroundStyle(Color.errorRed)
                    .accessibilityInfo("Disconnect Google Calendar", hint: "Remove your Google account")
                }
            } else {
                HStack {
                    Image(systemName: "g.circle.fill")
                        .foregroundStyle(Color.accent)
                        .accessibilityHidden(true)
                    Text("Google Calendar")
                    Spacer()
                    Text("Not Connected")
                        .font(.caption)
                        .foregroundStyle(Color.secondaryLabel)
                }
                // A failed connect showed only on the dashboard card, behind this screen.
                if let err = eventsVM.googleConnectError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(Color.errorRed)
                }
                Button("Connect Google Calendar") {
                    Task { await eventsVM.reconnectGoogle() }
                }
                .foregroundStyle(Color.accent)
                .accessibilityInfo("Connect Google Calendar", hint: "Sign in with your Google account to sync events")
            }
        }
    }
}

// MARK: - SettingsView sections (Todoist, Spotify, Photos, Temperature)

private extension SettingsView {
    // MARK: - Todoist

    var todoistSection: some View {
        Section("Todoist") {
            if tasksVM.isConnected {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.successGreen)
                        .accessibilityHidden(true)
                    Text("Connected")
                    Spacer()
                    Button("Disconnect") {
                        Task { await tasksVM.disconnectTodoist() }
                    }
                    .rowButtonStyle()
                    .foregroundStyle(Color.errorRed)
                    .accessibilityInfo("Disconnect Todoist", hint: "Remove your Todoist API token")
                }
            } else {
                SecureField("API token", text: $todoistInput)
                    .textContentType(.password)
                    .accessibilityLabel("Todoist API token")
                if let err = todoistConnectError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(Color.errorRed)
                }
                Button {
                    guard !todoistInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        todoistConnectError = "Enter your Todoist API token."
                        return
                    }
                    isConnectingTodoist = true
                    todoistConnectError = nil
                    Task {
                        do {
                            try await tasksVM.connectTodoist(apiToken: todoistInput)
                            todoistInput = ""
                        } catch TaskServiceError.authenticationFailed {
                            // The general message says to re-connect in Settings, which is where the user is.
                            todoistConnectError = "Todoist didn't accept that token. Check it and try again."
                        } catch {
                            todoistConnectError = error.localizedDescription
                        }
                        isConnectingTodoist = false
                    }
                } label: {
                    if isConnectingTodoist {
                        ProgressView()
                    } else {
                        Text("Connect Todoist")
                    }
                }
                .foregroundStyle(Color.accent)
                .disabled(isConnectingTodoist)
                .accessibilityInfo("Connect Todoist", hint: "Validate and store your Todoist API token")
            }
        }
    }

    // MARK: - Todoist project picker

    @ViewBuilder
    var todoistProjectsSection: some View {
        if tasksVM.isConnected {
            Section {
                if tasksVM.isLoadingProjects {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("Loading projects…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if tasksVM.projectsLoadFailed {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Could not load projects.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Retry") {
                            Task { await tasksVM.reloadProjects() }
                        }
                        .font(.caption)
                        .foregroundStyle(Color.accent)
                        .accessibilityInfo("Retry loading projects", hint: "Fetch your Todoist project list again")
                    }
                } else {
                    // The names the Tasks panel uses, so two projects with one name can be told apart.
                    let names = TodoistService.sectionNames(for: tasksVM.availableProjects)
                    ForEach(tasksVM.availableProjects) { project in
                        projectToggleRow(project, name: names[project.id] ?? project.name)
                    }
                }
            } header: {
                Text("Todoist Projects")
            } footer: {
                Text("Selected projects appear in Tasks. Leave all unselected to show everything.")
            }
        }
    }

    /// Reads and writes the saved choice itself, not a copy: on the Mac the Settings window and the sidebar's
    /// Settings can be open together, and a copy in one overwrote ticks made in the other.
    private func projectToggleRow(_ project: TaskProject, name: String) -> some View {
        let isSelected = config.selectedTodoistProjectIDs.contains(project.id)
        return Button {
            var chosen = config.selectedTodoistProjectIDs
            if let index = chosen.firstIndex(of: project.id) {
                chosen.remove(at: index)
            } else {
                chosen.append(project.id)
            }
            config.selectedTodoistProjectIDs = chosen
            // The choice is applied when tasks are fetched, so fetch now; otherwise the Tasks panel kept the old
            // list until its next five-minute refresh. A newer fetch supersedes an older one still in flight.
            Task { await tasksVM.refresh() }
        } label: {
            HStack {
                Text(name)
                    .foregroundStyle(.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accent)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityIdentifier("todoistProject_\(project.id)")
        .accessibilityLabel(name)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint("Double tap to toggle project selection")
    }

    // MARK: - Photo Album

    var photoAlbumSection: some View {
        Section("Photo Album") {
            if let albumName = config.selectedAlbumName {
                HStack {
                    Image(systemName: "photo.on.rectangle")
                        .foregroundStyle(Color.accent)
                        .accessibilityHidden(true)
                    Text(albumName)
                    Spacer()
                    Button("Change") { isSelectingAlbum = true }
                        .font(.buttonLabel)
                        .foregroundStyle(Color.accent)
                        .accessibilityInfo("Change photo album", hint: "Select a different shared album")
                }
            } else {
                Button {
                    isSelectingAlbum = true
                } label: {
                    Label("Select Album", systemImage: "photo.on.rectangle")
                        .foregroundStyle(Color.accent)
                }
                .accessibilityInfo("Select Album", hint: "Choose an iCloud shared album to display in the gallery")
            }
        }
    }

    // MARK: - Temperature Unit

    var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: $config.appearanceMode) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .accessibilityInfo("Theme", hint: "Choose light, dark, automatic by time of day, or follow the system")
        }
    }

    /// Wall-mounted iPad option (hidden on iPhone, Mac and tvOS).
    @ViewBuilder
    var displaySection: some View {
        #if os(iOS)
            if UIDevice.current.userInterfaceIdiom == .pad {
                Section {
                    Toggle("Always-on display", isOn: $config.alwaysOnDisplay)
                        .accessibilityInfo(
                            "Always-on display",
                            hint: "Keeps the iPad awake and protects the screen from burn-in"
                        )
                } header: {
                    Text("Display")
                } footer: {
                    Text(
                        "For a wall-mounted iPad: never auto-locks, shifts the layout slightly each minute, and "
                            + "shows a photo and clock animation after 10 idle minutes. Tap to return."
                    )
                }
            }
        #endif
    }

    var temperatureSection: some View {
        Section("Temperature") {
            Toggle("Use Fahrenheit", isOn: $config.useFahrenheit)
                .accessibilityInfo("Use Fahrenheit", hint: "Display temperatures in Fahrenheit instead of Celsius")
        }
    }
}

// MARK: - Row buttons

extension View {
    /// For a button that shares a Form row with a label. With the automatic style an iOS Form makes the whole
    /// row the button's hit target, so a tap on "Connected" ran Disconnect. The Mac keeps its push button.
    func rowButtonStyle() -> some View {
        #if os(iOS)
            buttonStyle(.borderless)
        #else
            self
        #endif
    }
}
