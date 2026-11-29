//
//  DiningMenuBrowserView.swift
//  PennMobile
//
//  Full-screen menu search: search bar, Filter / meal / date chips, hall tabs,
//  collapsible hall + station cards, and an item detail sheet.
//

import SwiftUI
import PennMobileShared

// MARK: - Dietary tags

/// Everything we can recognise from an item's label icons.
/// "Show only" tags must be present on an item; "exclude" tags (allergens) must not be.
enum DietaryTag: CaseIterable, Hashable, Identifiable {
    // Show only
    case vegetarian, vegan, glutenFree, halal, kosher, jain
    // Exclude
    case peanut, treeNut, sesame, fish, wheat, milk, egg, soy, shellfish

    var id: Self { self }

    var isAllergen: Bool {
        switch self {
        case .vegetarian, .vegan, .glutenFree, .halal, .kosher, .jain: return false
        default: return true
        }
    }

    static var showOnly: [DietaryTag] { allCases.filter { !$0.isAllergen } }
    static var exclude: [DietaryTag] { allCases.filter { $0.isAllergen } }

    var title: String {
        switch self {
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        case .glutenFree: return "Gluten-free"
        case .halal: return "Halal"
        case .kosher: return "Kosher"
        case .jain: return "Jain"
        case .peanut: return "Peanut"
        case .treeNut: return "Tree Nut"
        case .sesame: return "Sesame"
        case .fish: return "Fish"
        case .wheat: return "Wheat/Gluten"
        case .milk: return "Milk"
        case .egg: return "Egg"
        case .soy: return "Soy"
        case .shellfish: return "Shellfish"
        }
    }

    var chipTitle: String { isAllergen ? "No \(title)" : "Only \(title)" }

    var badgeText: String {
        switch self {
        case .vegetarian: return "V"
        case .vegan: return "VG"
        case .glutenFree: return "GF"
        case .halal: return "H"
        case .kosher: return "K"
        case .jain: return "J"
        case .peanut: return "P"
        case .treeNut: return "TN"
        case .sesame: return "SE"
        case .fish: return "F"
        case .wheat: return "W"
        case .milk: return "M"
        case .egg: return "E"
        case .soy: return "S"
        case .shellfish: return "SF"
        }
    }

    var badgeColor: Color {
        switch self {
        case .vegetarian: return Color(red: 0.24, green: 0.42, blue: 0.30)
        case .vegan: return Color(red: 0.50, green: 0.50, blue: 0.28)
        case .glutenFree: return Color(red: 0.55, green: 0.38, blue: 0.22)
        case .halal: return Color(red: 0.12, green: 0.45, blue: 0.52)
        case .kosher: return Color(red: 0.20, green: 0.35, blue: 0.65)
        case .jain: return Color(red: 0.95, green: 0.53, blue: 0.33)
        default: return Color(white: 0.2)
        }
    }

    /// Text to look for in an allergen icon's name (lowercased).
    /// ADJUST HERE if a tag never matches: print
    /// `item.getAllergens().map(\.imagePath)` to see the real names.
    fileprivate func matches(_ icon: String) -> Bool {
        switch self {
        case .vegetarian: return icon.contains("vegetarian")
        case .vegan: return icon.contains("vegan")
        case .glutenFree: return icon.contains("without gluten") || icon.contains("gluten-free") || icon.contains("gluten free")
        case .halal: return icon.contains("halal")
        case .kosher: return icon.contains("kosher")
        case .jain: return icon.contains("jain")
        case .peanut: return icon.contains("peanut")
        case .treeNut: return icon.contains("tree nut")
        case .sesame: return icon.contains("sesame")
        case .fish: return icon.contains("fish") && !icon.contains("shellfish")
        case .wheat: return icon.contains("wheat")
        case .milk: return icon.contains("milk")
        case .egg: return icon.contains("egg")
        case .soy: return icon.contains("soy")
        case .shellfish: return icon.contains("shellfish")
        }
    }

    /// All tags an item has (vegan items also count as vegetarian).
    static func tags(for item: DiningStationItem) -> Set<DietaryTag> {
        let icons = item.getAllergens().map { $0.imagePath.lowercased() }
        var found = Set(allCases.filter { tag in icons.contains { tag.matches($0) } })
        if found.contains(.vegan) { found.insert(.vegetarian) }
        return found
    }

    /// Tags to show as badges (a vegan item shows VG, not VG + V).
    static func badges(for item: DiningStationItem) -> [DietaryTag] {
        var found = Self.tags(for: item)
        if found.contains(.vegan) { found.remove(.vegetarian) }
        return allCases.filter { found.contains($0) }
    }
}

// MARK: - Result models

private struct StationResult: Identifiable {
    let id: String
    let name: String
    let items: [DiningStationItem]
}

private struct HallResult: Identifiable {
    let venue: DiningVenue
    let stations: [StationResult]
    var id: Int { venue.id }
}

// MARK: - Entry pill (use this in DiningVenueView)

struct DiningMenuSearchPill: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                Text("Search Dining")
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.uiCardBackground, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search dining")
    }
}

// MARK: - Search screen

struct DiningMenuBrowserView: View {
    // If your branch still calls this DiningViewModel, change the type name here.
    @ObservedObject private var diningVM = DiningViewModelSwiftUI.instance

    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @AppStorage("diningMenuRecentSearches") private var recentRaw = ""

    @State private var searchText = ""
    @State private var appliedTags: Set<DietaryTag> = []
    @State private var selectedMeal: String?
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var selectedHallID: Int?
    @State private var collapsedHalls: Set<Int> = []
    @State private var collapsedStations: Set<String> = []
    @State private var detailItem: DiningStationItem?
    @State private var showFilters = false
    @State private var hasLoaded = false
    @State private var isLoadingMenus = false

    private enum Suggestion: Hashable, Identifiable {
        case term(String)
        case tag(DietaryTag)
        var id: Self { self }
    }

    // Placeholder suggestions: edit freely.
    private let recommended: [Suggestion] = [.term("Tofu"), .tag(.vegetarian)]

    // MARK: Derived data

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showSuggestions: Bool {
        trimmedQuery.isEmpty && appliedTags.isEmpty
    }

    private var recents: [String] {
        recentRaw.split(separator: "\n").map(String.init)
    }

    private var allVenues: [DiningVenue] {
        diningVM.ordering.flatMap { type in
            diningVM.favoriteVenues.filter { $0.venueType == type } + (diningVM.diningVenues[type] ?? [])
        }
    }

    private var allMenus: [DiningMenu] {
        diningVM.diningMenus.values.flatMap { $0.menus }
    }

    /// Meal names across all halls, earliest first.
    private var mealOptions: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for menu in allMenus.sorted(by: { $0.startTime < $1.startTime }) where seen.insert(menu.service).inserted {
            result.append(menu.service)
        }
        return result
    }

    /// Meal being served now (or next / last for today, earliest for other days).
    private var autoMeal: String? {
        let menus = allMenus
        guard !menus.isEmpty else { return nil }
        if Calendar.current.isDateInToday(selectedDate) {
            let now = Date()
            if let current = menus.first(where: { $0.startTime <= now && now < $0.endTime }) {
                return current.service
            }
            if let next = menus.filter({ $0.startTime > now }).min(by: { $0.startTime < $1.startTime }) {
                return next.service
            }
            return menus.max(by: { $0.endTime < $1.endTime })?.service
        }
        return menus.min(by: { $0.startTime < $1.startTime })?.service
    }

    private var activeMeal: String? {
        if let selectedMeal, mealOptions.contains(selectedMeal) { return selectedMeal }
        return autoMeal
    }

    private func menu(for venue: DiningVenue) -> DiningMenu? {
        guard let meal = activeMeal else { return nil }
        return (diningVM.diningMenus[venue.id]?.menus ?? []).first { $0.service == meal }
    }

    private var tabHalls: [DiningVenue] {
        allVenues.filter { menu(for: $0) != nil }
    }

    /// Diet tags that appear on at least one item today (others are greyed out in the filter sheet).
    private var availableTags: Set<DietaryTag> {
        allMenus
            .flatMap { $0.stations }
            .flatMap { $0.items }
            .reduce(into: Set<DietaryTag>()) { $0.formUnion(DietaryTag.tags(for: $1)) }
    }

    private func passesFilters(_ item: DiningStationItem) -> Bool {
        guard !appliedTags.isEmpty else { return true }
        let itemTags = DietaryTag.tags(for: item)
        for tag in appliedTags {
            if tag.isAllergen {
                if itemTags.contains(tag) { return false }
            } else if !itemTags.contains(tag) {
                return false
            }
        }
        return true
    }

    private var hallResults: [HallResult] {
        let query = trimmedQuery
        let hasQuery = !query.isEmpty

        return allVenues.compactMap { venue in
            if let hall = selectedHallID, hall != venue.id { return nil }
            guard let menu = menu(for: venue) else { return nil }

            // Hall name matches -> keep everything; station name matches -> keep that station;
            // otherwise only items whose own name matches.
            let hallMatches = !hasQuery || venue.name.localizedCaseInsensitiveContains(query)

            let stations: [StationResult] = menu.stations.compactMap { station in
                let stationMatches = hallMatches || station.name.localizedCaseInsensitiveContains(query)
                let items = station.items.filter { item in
                    passesFilters(item) && (stationMatches || item.name.localizedCaseInsensitiveContains(query))
                }
                guard !items.isEmpty else { return nil }
                return StationResult(id: "\(venue.id)-\(station.name)", name: station.name, items: items)
            }
            guard !stations.isEmpty else { return nil }
            return HallResult(venue: venue, stations: stations)
        }
    }

    private var dateChipText: String {
        selectedDate.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year())
    }

    // MARK: Actions

    private func toggle<T: Hashable>(_ value: T, in set: inout Set<T>) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }

    private func saveRecent(_ term: String) {
        guard !term.isEmpty else { return }
        var list = recents.filter { $0.caseInsensitiveCompare(term) != .orderedSame }
        list.insert(term, at: 0)
        recentRaw = list.prefix(5).joined(separator: "\n")
    }

    private func removeRecent(_ term: String) {
        recentRaw = recents.filter { $0 != term }.joined(separator: "\n")
    }

    private func loadMenus(for date: Date) async {
        isLoadingMenus = true
        // Only cache today's menus so browsing other days never overwrites them.
        await diningVM.refreshMenus(cache: Calendar.current.isDateInToday(date), at: date)
        isLoadingMenus = false
    }

    // MARK: Body

    var body: some View {
        VStack(spacing: 0) {
            topBar
            chipRow
            activeFilterRow
            if showSuggestions {
                suggestions
            } else {
                results
            }
        }
        .background(Color(.systemBackground))
        .sheet(item: $detailItem) { item in
            DiningItemDetailSheet(item: item)
        }
        .task {
            await diningVM.refreshVenues()
            await diningVM.refreshMenus(cache: true)
            hasLoaded = true
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { searchFocused = true }
        }
        .onDisappear {
            // Put today's menus back for the rest of the app if we browsed another day.
            if !Calendar.current.isDateInToday(selectedDate) {
                Task { await diningVM.refreshMenus(cache: true) }
            }
        }
        .onChange(of: selectedDate) {
            Task { await loadMenus(for: selectedDate) }
        }
        .onChange(of: activeMeal) {
            if let id = selectedHallID, !tabHalls.contains(where: { $0.id == id }) {
                selectedHallID = nil
            }
        }
        .onChange(of: showFilters) {
            if showFilters { searchFocused = false }
        }
    }

    // MARK: Top bar + chips

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("Close search")

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                TextField("Search Dining", text: $searchText)
                    .focused($searchFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { saveRecent(trimmedQuery) }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 1)
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var mealBinding: Binding<String> {
        Binding(get: { activeMeal ?? "" }, set: { selectedMeal = $0 })
    }

    private var chipRow: some View {
        HStack(spacing: 8) {
            Button {
                showFilters = true
            } label: {
                chipLabel("Filter", chevron: showFilters ? "chevron.up" : "chevron.down")
            }

            Menu {
                Picker("Meal", selection: mealBinding) {
                    ForEach(mealOptions, id: \.self) { meal in
                        Text(meal).tag(meal)
                    }
                }
            } label: {
                chipLabel(activeMeal ?? "Meal", chevron: "chevron.down")
            }

            Button {
                showFilters = true
            } label: {
                chipLabel(dateChipText, chevron: nil)
            }

            Spacer()
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        .sheet(isPresented: $showFilters) {
            DiningFilterSheet(
                mealOptions: mealOptions,
                available: availableTags,
                initialMeal: activeMeal,
                initialDate: selectedDate,
                initialTags: appliedTags
            ) { meal, date, tags in
                selectedMeal = meal
                selectedDate = Calendar.current.startOfDay(for: date)
                appliedTags = tags
            }
        }
    }

    private func chipLabel(_ title: String, chevron: String?) -> some View {
        HStack(spacing: 4) {
            Text(title)
            if let chevron {
                Image(systemName: chevron)
                    .font(.caption2.weight(.bold))
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder private var activeFilterRow: some View {
        if !appliedTags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DietaryTag.allCases.filter { appliedTags.contains($0) }) { tag in
                        Button {
                            appliedTags.remove(tag)
                        } label: {
                            HStack(spacing: 4) {
                                Text(tag.chipTitle)
                                Image(systemName: "xmark")
                                    .font(.caption2.weight(.bold))
                            }
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .accessibilityLabel("Remove filter \(tag.chipTitle)")
                    }
                }
                .padding(.horizontal)
            }
            .padding(.top, 8)
        }
    }

    // MARK: Suggestions (empty search, no filters)

    private var suggestions: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !recents.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recent Searches")
                            .font(.footnote.weight(.semibold))
                        ForEach(recents, id: \.self) { term in
                            HStack(spacing: 12) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundStyle(.secondary)
                                Text(term)
                                Spacer()
                                Button {
                                    removeRecent(term)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .accessibilityLabel("Remove \(term)")
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                            .onTapGesture { searchText = term }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Recommended")
                        .font(.footnote.weight(.semibold))
                    HStack(spacing: 8) {
                        ForEach(recommended) { suggestion in
                            Button {
                                switch suggestion {
                                case .term(let term): searchText = term
                                case .tag(let tag): appliedTags.insert(tag)
                                }
                            } label: {
                                switch suggestion {
                                case .term(let term): chipLabel(term, chevron: nil)
                                case .tag(let tag): chipLabel(tag.title, chevron: nil)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Results

    @ViewBuilder private var results: some View {
        let list = hallResults

        VStack(spacing: 0) {
            hallTabs
            Divider()

            if isLoadingMenus || (!hasLoaded && list.isEmpty) {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if list.isEmpty {
                ContentUnavailableView(
                    "No matches",
                    systemImage: "magnifyingglass",
                    description: Text("Try a different search, meal, or date, or loosen your filters.")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        ForEach(list) { hall in
                            hallSection(hall)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 16)
                    .padding(.bottom, 32)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
    }

    private var hallTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                tab("All", isSelected: selectedHallID == nil) { selectedHallID = nil }
                ForEach(tabHalls, id: \.id) { venue in
                    tab(venue.name, isSelected: selectedHallID == venue.id) { selectedHallID = venue.id }
                }
            }
            .padding(.horizontal)
        }
        .padding(.top, 10)
    }

    private func tab(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(isSelected ? .bold : .regular))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .padding(.bottom, 6)
                .overlay(alignment: .bottom) {
                    if isSelected {
                        Rectangle().frame(height: 1.5)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func hallSection(_ hall: HallResult) -> some View {
        let isCollapsed = collapsedHalls.contains(hall.id)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(hall.venue.name.uppercased())
                    .font(.system(size: 18, weight: .heavy))
                Spacer()
                Button {
                    toggle(hall.id, in: &collapsedHalls)
                } label: {
                    Image(systemName: isCollapsed ? "plus.circle.fill" : "minus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.primary)
                }
                .accessibilityLabel(isCollapsed ? "Expand \(hall.venue.name)" : "Collapse \(hall.venue.name)")
            }

            if !isCollapsed {
                ForEach(hall.stations) { station in
                    stationCard(station)
                }
            }
        }
    }

    private func stationCard(_ station: StationResult) -> some View {
        let isCollapsed = collapsedStations.contains(station.id)
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                toggle(station.id, in: &collapsedStations)
            } label: {
                HStack {
                    Text(NSString(string: station.name).localizedCapitalized)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                        .font(.footnote.weight(.semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)

            if !isCollapsed {
                ForEach(station.items) { item in
                    itemRow(item)
                }
            }
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(.systemGray3), lineWidth: 1))
    }

    private func itemRow(_ item: DiningStationItem) -> some View {
        Button {
            searchFocused = false
            detailItem = item
        } label: {
            HStack(alignment: .center, spacing: 6) {
                Text(NSString(string: item.name).localizedCapitalized)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                ForEach(DietaryTag.badges(for: item)) { tag in
                    DietBadge(tag: tag)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }
}

// MARK: - Badge

private struct DietBadge: View {
    let tag: DietaryTag

    var body: some View {
        Text(tag.badgeText)
            .font(.system(size: 9, weight: .bold))
            .minimumScaleFactor(0.6)
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(tag.badgeColor, in: Circle())
            .accessibilityLabel(tag.isAllergen ? "Contains \(tag.title)" : tag.title)
    }
}

// MARK: - Filter sheet

private struct DiningFilterSheet: View {
    @Environment(\.dismiss) private var dismiss

    let mealOptions: [String]
    let available: Set<DietaryTag>
    let onSave: (String?, Date, Set<DietaryTag>) -> Void

    @State private var meal: String
    @State private var date: Date
    @State private var tags: Set<DietaryTag>

    private static let navy = Color(uiColor: UIColor {
        $0.userInterfaceStyle == .dark ? .white : UIColor(red: 0.05, green: 0.17, blue: 0.33, alpha: 1)
    })

    private static let dateRange: ClosedRange<Date> = {
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start
        return start...end
    }()

    init(
        mealOptions: [String],
        available: Set<DietaryTag>,
        initialMeal: String?,
        initialDate: Date,
        initialTags: Set<DietaryTag>,
        onSave: @escaping (String?, Date, Set<DietaryTag>) -> Void
    ) {
        self.mealOptions = mealOptions
        self.available = available
        self.onSave = onSave
        _meal = State(initialValue: initialMeal ?? mealOptions.first ?? "")
        _date = State(initialValue: initialDate)
        _tags = State(initialValue: initialTags)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Filter")
                    .font(.headline)
                    .frame(maxWidth: .infinity)

                HStack {
                    Text("Date")
                        .font(.headline)
                    Spacer()
                    DatePicker("Date", selection: $date, in: Self.dateRange, displayedComponents: .date)
                        .labelsHidden()
                }

                mealPicker

                section("Show Only", DietaryTag.showOnly)
                section("Exclude", DietaryTag.exclude)

                Text("Based on dining hall labels. Always check with staff if you have an allergy. Greyed-out options have no label data for these menus.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                buttons
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var mealPicker: some View {
        if mealOptions.count > 1 {
            if mealOptions.count <= 4 {
                Picker("Meal", selection: $meal) {
                    ForEach(mealOptions, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            } else {
                Picker("Meal", selection: $meal) {
                    ForEach(mealOptions, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
            }
        }
    }

    /// Two columns, filled top-to-bottom like the design.
    private func section(_ title: String, _ options: [DietaryTag]) -> some View {
        let split = (options.count + 1) / 2
        return VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            HStack(alignment: .top, spacing: 12) {
                column(Array(options.prefix(split)))
                column(Array(options.dropFirst(split)))
            }
        }
    }

    private func column(_ options: [DietaryTag]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(options) { tag in
                checkbox(tag)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func checkbox(_ tag: DietaryTag) -> some View {
        let isOn = tags.contains(tag)
        let isEnabled = available.contains(tag) || isOn
        return Button {
            if isOn { tags.remove(tag) } else { tags.insert(tag) }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isOn ? Self.navy : Color.clear)
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Self.navy, lineWidth: 1.5)
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(.systemBackground))
                    }
                }
                .frame(width: 24, height: 24)
                Text(tag.title)
                    .foregroundStyle(Self.navy)
            }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button {
                tags = []
            } label: {
                Text("Clear")
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(.systemGray4), in: Capsule())
            }

            Button {
                onSave(meal.isEmpty ? nil : meal, date, tags)
                dismiss()
            } label: {
                Text("Save")
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.accentColor, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }
}

// MARK: - Item detail sheet

private struct DiningItemDetailSheet: View {
    let item: DiningStationItem

    var body: some View {
        let badges = DietaryTag.badges(for: item)
        let ingredients = Self.ingredientList(item.ingredients)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(NSString(string: item.name).localizedCapitalized)
                    .font(.title2.bold())

                if !badges.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(badges) { tag in
                            pill(tag)
                        }
                    }
                }

                if !item.description.isEmpty {
                    Text(item.description)
                        .font(.footnote)
                        .italic()
                        .foregroundStyle(.secondary)
                }

                if let calories = item.nutritionInfo["Calories"], !calories.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nutritional Information")
                            .font(.headline)
                        if let serving = item.nutritionInfo["Serving Size"], !serving.isEmpty {
                            Text("Serving Size: \(serving)")
                                .font(.caption)
                        }
                        NutritionGrid(info: item.nutritionInfo)
                            .padding(.top, 4)
                    }
                }

                if !ingredients.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ingredients")
                            .font(.headline)
                        FlowLayout(spacing: 6) {
                            ForEach(ingredients, id: \.self) { ingredient in
                                Text(ingredient)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color(.systemGray5), in: Capsule())
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .presentationDetents([.fraction(0.75), .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func pill(_ tag: DietaryTag) -> some View {
        if tag.isAllergen {
            Label("Contains \(tag.title)", systemImage: "exclamationmark.circle")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(white: 0.2), in: Capsule())
        } else {
            Text(tag.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(tag.badgeColor, in: Capsule())
        }
    }

    /// Top-level ingredient names only: drops "(...)" sub-ingredient lists, trims, removes duplicates.
    private static func ingredientList(_ raw: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        for character in raw {
            if character == "(" { depth += 1; continue }
            if character == ")" { depth = max(0, depth - 1); continue }
            if depth > 0 { continue }
            if character == "," {
                parts.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        parts.append(current)

        var seen = Set<String>()
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .filter { seen.insert($0.lowercased()).inserted }
    }
}

private struct NutritionGrid: View {
    let info: [String: String]

    private let rows: [(String, String)] = [
        ("Calories", "Sodium"),
        ("Total Fat", "Total Carbohydrate"),
        ("Saturated Fat", "Dietary Fiber"),
        ("Trans Fat", "Sugars"),
        ("Cholesterol", "Protein")
    ]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(spacing: 16) {
                    cell(rows[index].0)
                    cell(rows[index].1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(index % 2 == 1 ? Color(.systemGray5) : Color.clear)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(.systemGray3), lineWidth: 1))
    }

    private func cell(_ key: String) -> some View {
        HStack(spacing: 4) {
            Text(key).bold()
            Spacer(minLength: 4)
            Text(info[key] ?? "—")
        }
        .font(.footnote)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Flow layout (wrapping chips)

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0

        for subview in subviews {
            // A chip is never wider than the row; long text wraps instead.
            let size = subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, min(x - spacing, maxWidth))
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
