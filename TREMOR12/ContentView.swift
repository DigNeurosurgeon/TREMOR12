//  ContentView.swift
//  TREMOR12

import SwiftUI

struct ContentView: View {
    @State private var recorder = TremorRecorder()

    var body: some View {
        TabView {
            RecordView(recorder: recorder)
                .tabItem { Label("Record", image: "Tab-Ruler") }
            InfoView()
                .tabItem { Label("More", image: "Tab-More") }
        }
        .tint(.tremorBrown)
    }
}
