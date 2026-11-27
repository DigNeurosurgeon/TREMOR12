//  RecordView.swift
//  TREMOR12

import SwiftUI
import UIKit

struct RecordView: View {
    let recorder: TremorRecorder
    @State private var showResearchNotice = false
    @State private var researchNoticeShown = false
    @State private var showActions = false
    @State private var showMemoryWarning = false
    @State private var confirmDelete = false
    @State private var exportItem: ExportItem?
    @State private var lastExportURL: URL?
    @State private var exportFailed = false
    @State private var actionsPending = false   // a recording was stopped by the system (background, tab change): ask what to do on return
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                Text("Record parameters and export as CSV")
                    .font(.title3).multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button {
                    toggle()
                } label: {
                    Text(recorder.isRecording ? "Stop" : "Record")
                        .font(.system(size: 44, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 120)
                }
                .buttonStyle(.bordered)
                .tint(.tremorBrown)
                .padding(.horizontal)
                .accessibilityHint(recorder.isRecording ? "Stops the recording" : "Starts recording motion data")
                if recorder.isRecording { ProgressView().controlSize(.large) }
                Text("\(recorder.sampleCount) samples")
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                if recorder.unavailable {
                    Text("Motion data is not available on this device.").foregroundStyle(.red)
                }
                Spacer()
            }
            .padding()
            .navigationTitle("TREMOR12")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                        .disabled(!recorder.hasSamples || recorder.isRecording)
                        .accessibilityLabel("Delete samples")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { export() } label: { Image(systemName: "square.and.arrow.up") }
                        .disabled(!recorder.hasSamples || recorder.isRecording)
                        .accessibilityLabel("Export data")
                }
            }
        }
        .onAppear {
            if !researchNoticeShown { researchNoticeShown = true; showResearchNotice = true }
            else if actionsPending { actionsPending = false; showActions = true }
        }
        .onDisappear { if recorder.isRecording { recorder.stop(); actionsPending = true } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, recorder.isRecording { recorder.stop(); actionsPending = true }
            else if phase == .active, actionsPending, !showResearchNotice { actionsPending = false; showActions = true }
        }
        .alert("No motion data", isPresented: noDataBinding) {
            Button("OK", role: .cancel) {}
        } message: { Text("No data was received from the motion sensor, so the recording was stopped.") }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            if recorder.isRecording { recorder.stop(); showMemoryWarning = true }
        }
        .alert("Warning", isPresented: $showResearchNotice) {
            Button("I understand", role: .cancel) {}
        } message: {
            Text("This tool is only meant for research and not for direct patient treatment.")
        }
        .confirmationDialog("What do you want to do?", isPresented: $showActions, titleVisibility: .visible) {
            actionButtons
        }
        .confirmationDialog("Continuing measurements may result in loss of data or crashing the app. What do you want to do?",
                            isPresented: $showMemoryWarning, titleVisibility: .visible) {
            actionButtons
        }
        .confirmationDialog("Are you sure you want to delete the samples?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { recorder.deleteAll() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Error", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        } message: { Text("CSV file could not be created.") }
        .sheet(item: $exportItem, onDismiss: { if let url = lastExportURL { TremorRecorder.removeExport(url); lastExportURL = nil } }) { item in
            ActivityView(url: item.url).ignoresSafeArea()
        }
    }

    @ViewBuilder private var actionButtons: some View {
        Button("Continue measurements") { recorder.start() }
        Button("Export data") { export() }
        Button("Delete data", role: .destructive) { confirmDelete = true }
        Button("Cancel", role: .cancel) {}
    }

    private var noDataBinding: Binding<Bool> {
        Binding(get: { recorder.noData }, set: { if !$0 { recorder.acknowledgeNoData() } })
    }

    private func toggle() {
        if recorder.isRecording { recorder.stop(); showActions = true } else { recorder.start() }
    }

    private func export() {
        do { let url = try recorder.makeCSVFile(); lastExportURL = url; exportItem = ExportItem(url: url) } catch { exportFailed = true }
    }
}

struct ExportItem: Identifiable { let id = UUID(); let url: URL }

struct ActivityView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
