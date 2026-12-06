//
//  RefactorDiningHallMenuSubview.swift
//  PennMobile
//
//  Created by Jonathan Melitski on 1/14/25.
//  Copyright © 2025 PennLabs. All rights reserved.
//

import SwiftUI
import PennMobileShared



struct RefactorDiningHallMenuSubview: View {
    @ObservedObject private var diningVM = DiningViewModel.instance
    @StateObject private var vm: ViewModel
    /// Bottom of the pinned tab bar, in the enclosing vertical scroll view's visible coordinates.
    @State private var headerBottom: CGFloat = 0
    
    class ViewModel: ObservableObject {
        let venue: DiningVenue
        
        @Published var currentMenu: DiningMenu?
        
        @Published private(set) var menuDate: Date
        @Published private(set) var menus: [DiningMenu]
        
        @Published var focusedItem: DiningStationItem? = nil
        @Published var focusedStation: DiningStation? = nil
        
        @MainActor init(venue: DiningVenue) {
            self.venue = venue
            self.menuDate = Date.now
            self.menus = DiningViewModel.instance.diningMenus[venue.id]?.menus ?? []
            self.setMenuDay(date: Date.now)
        }
        
        func getStartingMenu() -> DiningMenu? {
            if let relevantMeal = venue.currentStatus().relevantMeal,
               let meal = menus.matchMenu(with: relevantMeal),
               Calendar.current.isDate(relevantMeal.starttime, inSameDayAs: menuDate) {
                return meal
            } else {
                return venue.mealsOnDate(menuDate).compactMap({ menus.matchMenu(with: $0) }).first
            }
        }
        
        func setMenuDay(date: Date) {
            self.menuDate = date
            Task { @MainActor in
                await DiningViewModel.instance.refreshMenus(cache: true, at: date)
                self.menus = DiningViewModel.instance.diningMenus[venue.id]?.menus ?? []
                self.currentMenu = getStartingMenu()
            }
        }
        
        func setFocusedStation(_ station: DiningStation?) {
            guard station != focusedStation else { return }
            self.focusedStation = station
        }
        
        func setFocusedItem(_ item: DiningStationItem?) {
            self.focusedItem = item
        }
        
        
    }
    
    init(venue: DiningVenue) {
        self._vm = StateObject(wrappedValue: ViewModel(venue: venue))
    }
    
    var body: some View {
        let boundDate = Binding {
            vm.menuDate
        } set: { newDate in
            vm.setMenuDay(date: newDate)
        }
        HStack {
            if let current = vm.currentMenu {
                let boundMenu = Binding {
                    current
                } set: { new in
                    withAnimation {
                        self.vm.currentMenu = new
                    }
                }
                Picker("Menu", selection: boundMenu) {
                    ForEach(vm.menus.sorted(by: { $0.startTime < $1.startTime }), id: \.self) { meal in
                        Text(meal.service)
                    }
                }.pickerStyle(MenuPickerStyle())
            } else {
                Text("Closed For Today")
            }
            Spacer()
            DatePicker("", selection: boundDate, in: Date.currentLocalDate...Date.currentLocalDate.add(minutes: 8640), displayedComponents: .date)
                .foregroundStyle(Color("componentForeground"))
                .padding()
            
        }
        
        if let current = vm.currentMenu {
            let stations = current.sortedStations
            ScrollViewReader { proxy in
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(stations, id: \.vertUID) { station in
                            VStack(alignment: .leading, spacing: 0) {
                                RefactorDiningStationHeader(station: station)
                                RefactorDiningStationBody(station: station)
                            }
                            .padding(.horizontal)
                            .environmentObject(vm)
                            // scrollTo(anchor: .top) puts the target at the scroll view's top edge,
                            // which is under the nav bar and tab bar. Place the target that far
                            // above the station so the station lands just below the tab bar.
                            .background(alignment: .top) {
                                Color.clear
                                    .frame(height: 1)
                                    .alignmentGuide(.top) { _ in headerBottom }
                                    .id(station.vertUID)
                            }
                            // The station crossing the bottom edge of the pinned bar is the focused one.
                            .onGeometryChange(for: Bool.self) { geo in
                                let frame = geo.frame(in: .scrollView(axis: .vertical))
                                return frame.minY <= headerBottom + 1 && frame.maxY > headerBottom + 1
                            } action: { isUnderHeader in
                                if isUnderHeader { vm.setFocusedStation(station) }
                            }
                        }
                    } header: {
                        DiningStationTabBar(stations: stations, focused: vm.focusedStation) { station in
                            vm.setFocusedStation(station)
                            withAnimation {
                                proxy.scrollTo(station.vertUID, anchor: .top)
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .scrollView(axis: .vertical)).maxY } action: {
                            headerBottom = $0
                        }
                    }
                }
            }
        }
    }
}

extension DiningMenu {
    var sortedStations: [DiningStation] {
        stations.sorted { DiningStation.getWeight(station: $0) < DiningStation.getWeight(station: $1) }
    }
}

/// Pinned, horizontally scrolling station tabs. Highlights the focused station
/// and keeps it in view; tapping a tab asks the parent to scroll to that station.
struct DiningStationTabBar: View {
    let stations: [DiningStation]
    let focused: DiningStation?
    let onSelect: (DiningStation) -> Void

    @Namespace private var selection

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(stations, id: \.horizUID) { station in
                        tab(station)
                    }
                }
                .padding(6)
            }
            .onChange(of: focused) {
                guard let focused else { return }
                withAnimation {
                    proxy.scrollTo(focused.horizUID, anchor: .center)
                }
            }
        }
        .stationTabBarBackground()
    }

    private func tab(_ station: DiningStation) -> some View {
        let isSelected = station == focused
        return Button {
            onSelect(station)
        } label: {
            Text(NSString(string: station.name).localizedCapitalized)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color.baseLabsBlue)
                            .matchedGeometryEffect(id: "selection", in: selection)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private extension View {
    /// iOS 26: a floating Liquid Glass capsule, like the system's own bars.
    /// Earlier: a full-width bar material with a hairline, matching the navigation bar.
    @ViewBuilder func stationTabBarBackground() -> some View {
        if #available(iOS 26.0, *) {
            self
                .clipShape(.capsule)
                .glassEffect(.regular, in: .capsule)
                .padding(.horizontal)
                .padding(.vertical, 6)
        } else {
            self
                .background(.bar)
                .overlay(alignment: .bottom) { Divider() }
        }
    }
}

struct RefactorDiningStationHeader: View {
    let station: DiningStation

    var body: some View {
        VStack {
            HStack {
                Text(NSString(string: station.name).localizedCapitalized)
                    .font(.title)
                    .bold()
                Spacer()
            }
        }
    }
}

struct RefactorDiningStationBody: View {
    let station: DiningStation
    let items: [DiningStationItem]
    @EnvironmentObject var vm: RefactorDiningHallMenuSubview.ViewModel
    
    
    init(station: DiningStation) {
        self.station = station
        self.items = station.items.sorted { el1, el2 in
//            if let el1ServingString = el1.nutritionInfo["Serving Size"],
//               let el2ServingString = el2.nutritionInfo["Serving Size"],
//               let el1ServingSize: Double = Double(el1ServingString.replacingOccurrences(of: "oz", with: "")),
//               let el2ServingSize: Double = Double(el2ServingString.replacingOccurrences(of: "oz", with: "")) {
//                
//                return el1ServingSize < el2ServingSize
//            }
            
            return el1.itemId < el2.itemId
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(items) { item in
                VStack(alignment: .leading) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            
                            Text(NSString(string: item.name).localizedCapitalized)
                                .bold()
                                .truncationMode(.tail)
                            // dietary icons
                            HStack(alignment: .center, spacing: 4) {
                                DiningItemAllergenStack(item)
                                
                                if let cals = item.nutritionInfo["Calories"] {
                                    if (!item.getAllergenImages().isEmpty) {
                                        Text("•")
                                    }
                                    
                                    Text("\(cals)cal")
                                }
                                
                                
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .rotationEffect(Angle(degrees: vm.focusedItem == item ? 90 : 0))
                    }
                    .contentShape(Rectangle()) // make the Spacer whitespace tappable too
                    
                    if vm.focusedItem == item {
                        NutritionLabelView(item: item)
                            .contentTransition(.interpolate)
                    }
                    
                }
                .onTapGesture {
                    withAnimation {
                        vm.setFocusedItem(vm.focusedItem == item ? nil : item)
                    }
                }
            }
        }
        .padding(.vertical)
    }
}

struct NutritionLabelView: View {
    let item: DiningStationItem
    
    var body: some View {
        let nutritionData = item.nutritionInfo
        VStack {
            if !item.description.isEmpty {
                Text("\"\(item.description)\"")
                    .italic()
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
            }
            
            // Don't show the label if there is no calories given
            // Since calories are the first piece of information given generally
            if let cals = item.nutritionInfo["Calories"], cals != "" {
                VStack(alignment: .leading, spacing: 4) {
                    // Header
                    Text("Nutrition Facts")
                        .font(.system(size: 24, weight: .heavy))
                        .padding(.bottom, 4)
                    
                    // Serving Size & Calories Row
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Serving Size")
                                .font(.caption)
                            Text(nutritionData["Serving Size"] ?? "")
                                .font(.caption)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Calories")
                                .font(.caption)
                            Text(nutritionData["Calories"] ?? "")
                                .font(.title)
                                .fontWeight(.black)
                        }
                    }
                    .padding(.vertical, 4)
                    
                    // Divider line similar to the label's rule
                    Divider()
                        .background(Color.primary)
                        .padding(.vertical, 2)
                    
                    // Nutrient details
                    VStack(spacing: 2) {
                        nutrientRow(title: "Total Fat", value: nutritionData["Total Fat"] ?? "")
                        nutrientRow(title: "Saturated Fat", value: nutritionData["Saturated Fat"] ?? "")
                        nutrientRow(title: "Trans Fat", value: nutritionData["Trans Fat"] ?? "")
                        nutrientRow(title: "Cholesterol", value: nutritionData["Cholesterol"] ?? "")
                        nutrientRow(title: "Sodium", value: nutritionData["Sodium"] ?? "")
                        nutrientRow(title: "Total Carbohydrate", value: nutritionData["Total Carbohydrate"] ?? "")
                        nutrientRow(title: "Dietary Fiber", value: nutritionData["Dietary Fiber"] ?? "")
                        nutrientRow(title: "Sugars", value: nutritionData["Sugars"] ?? "")
                        nutrientRow(title: "Protein", value: nutritionData["Protein"] ?? "")
                    }
                    
                    
                }
                .padding(8)
                // Mimic the bordered label look
                .background(Color(.systemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(Color.primary, lineWidth: 2)
                )
            }
            if item.ingredients != "" {
                // Ingredients Section
                HStack {
                    VStack(alignment: .leading) {
                        Text("Ingredients: \(item.ingredients)")
                            .font(.caption)
                            .multilineTextAlignment(.leading)
                        
                    }
                    Spacer()
                }
            }
        }
        .padding()
            
        
    }
    
    /// A helper function to build each nutrient row.
    @ViewBuilder private func nutrientRow(title: String, value: String) -> some View {
        if value != "" {
            HStack {
                Text(title)
                    .font(.footnote)
                Spacer()
                Text(value)
                    .font(.footnote)
            }
        }
    }
}
