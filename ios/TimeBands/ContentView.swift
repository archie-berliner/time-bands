import SwiftUI
import Combine

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.colorScheme) private var scheme

    @State private var instant = Date().timeIntervalSince1970
    @State private var isLive = true
    @State private var width: CGFloat = 360
    @State private var dragStart: TimeInterval?
    @State private var horizontalDrag: Bool?

    @State private var showAdd = false
    @State private var showEdit = false
    @State private var showOffice = false
    @State private var settingsFor: Place?
    @State private var showPins = false
    @State private var showPinPrompt = false
    @State private var pinName = ""
    @State private var showDate = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var pointsPerHour: CGFloat { max(44, min(84, width / 8)) }
    private var secondsPerPoint: Double { 3600 / Double(pointsPerHour) }
    private var accent: Color { Palette.of(scheme).accent }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: store.minimal ? 8 : 14) {
                    statusLine
                    ForEach(store.places) { place in
                        BandView(
                            place: place,
                            isHome: place.id == store.homeID,
                            homeTZ: store.home.timeZone,
                            instant: instant,
                            minimal: store.minimal,
                            showSky: store.showSky,
                            showOffice: store.showOffice,
                            pointsPerHour: pointsPerHour,
                            onTap: { dx in jump(by: Double(dx) * secondsPerPoint) }
                        )
                        .contextMenu { bandMenu(for: place) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { width = geo.size.width - 32 }
                            .onChange(of: geo.size.width) { _, new in width = new - 32 }
                    }
                )
            }
            .simultaneousGesture(dragGesture)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .sheet(isPresented: $showAdd) { AddPlaceView().environmentObject(store) }
            .sheet(isPresented: $showEdit) { EditPlacesView().environmentObject(store) }
            .sheet(isPresented: $showOffice) { OfficeHoursView().environmentObject(store) }
            .sheet(item: $settingsFor) { place in
                BandSettingsView(placeID: place.id).environmentObject(store)
            }
            .sheet(isPresented: $showPins) {
                PinsView(onSelect: { pin in jump(to: pin.date.timeIntervalSince1970) })
                    .environmentObject(store)
            }
            .sheet(isPresented: $showDate) {
                GoToDateView(start: instant, onGo: { t in jump(to: t) })
                    .environmentObject(store)
            }
            .alert("Pin this time", isPresented: $showPinPrompt) {
                TextField("Name, e.g. Team call", text: $pinName)
                Button("Pin") { store.addPin(name: pinName, at: instant) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(Fmt.date(instant, tz: store.home.timeZone, template: "EEEdMMMHHmm")) in \(store.home.label). It will show in the Pinned widget.")
            }
        }
        .tint(accent)
        .onReceive(ticker) { _ in
            if isLive { instant = Date().timeIntervalSince1970 }
        }
        .sensoryFeedback(.selection, trigger: Int((instant / 3600).rounded(.down)))
    }

    // MARK: Pieces

    private var statusLine: some View {
        HStack(spacing: 6) {
            Circle().fill(accent).frame(width: 7, height: 7).opacity(isLive ? 1 : 0.4)
            Text(statusText)
                .monospacedDigit()
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    /// "Live", "+2h 15m from now", or the date when it is more than a week away.
    private var statusText: String {
        if isLive { return "Live" }
        let diff = instant - Date().timeIntervalSince1970
        if abs(diff) <= 7 * 86400 { return Fmt.span(diff) }
        let tz = store.home.timeZone
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let sameYear = cal.component(.year, from: Date(timeIntervalSince1970: instant)) == cal.component(.year, from: Date())
        return Fmt.date(instant, tz: tz, template: sameYear ? "EEEdMMM" : "EEEdMMMyyyy")
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !isLive {
                Button {
                    pinName = ""
                    showPinPrompt = true
                } label: {
                    Image(systemName: "pin")
                }
                .accessibilityLabel("Pin this time")
                Button("Now", action: goNow)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
            }
            Button {
                showDate = true
            } label: {
                Image(systemName: "calendar")
            }
            .accessibilityLabel("Go to date")
            Menu {
                Button("Add place", systemImage: "plus") { showAdd = true }
                Button("Edit places", systemImage: "list.bullet") { showEdit = true }
                Button("Go to date…", systemImage: "calendar") { showDate = true }
                Button("Pinned times", systemImage: "pin") { showPins = true }
                Section {
                    Toggle("Daylight shading", systemImage: "sun.horizon", isOn: $store.showSky)
                    Toggle("Show office hours", systemImage: "briefcase", isOn: $store.showOffice)
                    Toggle("Minimal layout", systemImage: "rectangle.compress.vertical", isOn: $store.minimal)
                    Button("Default hours & sleep…", systemImage: "clock") { showOffice = true }
                }
                Section {
                    Text("Drag a band to move through time. Tap a spot to jump there. Long-press a band to set its colour and office hours.")
                }
            } label: {
                Image(systemName: "line.3.horizontal")
            }
            .accessibilityLabel("Menu")
        }
    }

    @ViewBuilder
    private func bandMenu(for place: Place) -> some View {
        Button("Band settings…", systemImage: "slider.horizontal.3") { settingsFor = place }
        Button("Make home", systemImage: "house") { store.homeID = place.id }
            .disabled(place.id == store.homeID)
        Button("Remove", systemImage: "trash", role: .destructive) { store.remove(place) }
            .disabled(store.places.count < 2)
    }



    // MARK: Moving through time

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if horizontalDrag == nil {
                    horizontalDrag = abs(value.translation.width) > abs(value.translation.height)
                }
                guard horizontalDrag == true else { return }
                if dragStart == nil {
                    dragStart = instant
                    isLive = false
                }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    instant = (dragStart ?? instant) - Double(value.translation.width) * secondsPerPoint
                }
            }
            .onEnded { value in
                defer { horizontalDrag = nil; dragStart = nil }
                guard horizontalDrag == true, let start = dragStart else { return }
                let flingPoints = Double(value.predictedEndTranslation.width - value.translation.width)
                let fling = max(-8 * 3600, min(8 * 3600, flingPoints * secondsPerPoint))
                let end = start - Double(value.translation.width) * secondsPerPoint - fling
                withAnimation(.spring(response: 0.55, dampingFraction: 1)) {
                    instant = snap(end)
                }
            }
    }

    private func jump(to t: TimeInterval) {
        isLive = false
        withAnimation(.spring(response: 0.5, dampingFraction: 1)) {
            instant = t
        }
    }

    private func jump(by seconds: Double) {
        isLive = false
        withAnimation(.spring(response: 0.35, dampingFraction: 1)) {
            instant = snap(instant + seconds)
        }
    }

    private func goNow() {
        withAnimation(.spring(response: 0.5, dampingFraction: 1)) {
            instant = Date().timeIntervalSince1970
        } completion: {
            isLive = true
            instant = Date().timeIntervalSince1970
        }
    }

    private func snap(_ t: TimeInterval) -> TimeInterval {
        (t / 900).rounded() * 900
    }
}
