//  InfoView.swift
//  TREMOR12

import SwiftUI

struct InfoView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("About") {
                    Text("TREMOR12 records 12 motion parameters of the phone (attitude, rotation rate, acceleration and gravity, each in three axes) and exports them as a CSV file for research. It does not analyse the data, make measurements for diagnosis or give treatment advice.")
                }
                Section("Privacy") {
                    Text("The app has no account, no network connection and no tracking. Recordings stay on the device until you export them. Do not put patient-identifying information in file names or messages when you share an export.")
                }
                Section("Maastricht DBS team") {
                    ForEach(["Prof. Yasin Temel, MD, PhD", "Linda Ackermans, MD, PhD", "Pieter Kubben, MD, PhD", "Mark Kuijf, MD, PhD",
                             "Maayke Oosterloo, MD, PhD", "Albert Leentjens, MD, PhD", "Annelien Duits, PhD", "Mark Janssen, MD, PhD", "Sven Ermans, MSc"], id: \.self) { Text($0) }
                }
                Section("Design & development") { Text("Pieter Kubben, MD, PhD") }
                Section("Contact") {
                    Link("Source code (GitHub)", destination: URL(string: "https://github.com/DigNeurosurgeon/TREMOR12")!)
                    Link("Email", destination: URL(string: "mailto:pieter.kubben@maastrichtuniversity.nl")!)
                }
                Section {
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("More")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
