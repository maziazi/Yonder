//
//  ShippingAddressesView.swift
//  Yonder — Provenance
//
//  Lets the user save more than one shipping address and pick which one a
//  mandate ships to.
//

import SwiftUI

struct ShippingAddressesView: View {
    @Environment(AppModel.self) private var model
    @State private var isPresentingAddAddress = false

    var body: some View {
        List {
            Section {
                ForEach(model.shippingAddresses) { address in
                    Button {
                        model.selectAddress(address)
                    } label: {
                        AddressRow(address: address, isSelected: address.id == model.selectedAddressID)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    for index in offsets {
                        model.deleteAddress(model.shippingAddresses[index])
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .energeticSurface()
        .navigationTitle("Shipping Addresses")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.selection()
                    isPresentingAddAddress = true
                } label: {
                    Label("Add Address", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $isPresentingAddAddress) {
            AddAddressSheet()
        }
    }
}

private struct AddressRow: View {
    let address: ShippingAddress
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(Brand.seal)
                .frame(width: 28)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(address.label)
                    .font(.subheadline.weight(.semibold))
                Text(address.recipientName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(address.singleLineSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Brand.seal)
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct AddAddressSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var label = ""
    @State private var recipientName = ""
    @State private var line1 = ""
    @State private var line2 = ""
    @State private var city = ""
    @State private var state = ""
    @State private var postalCode = ""
    @State private var country = "United States"

    private var canSubmit: Bool {
        !label.trimmingCharacters(in: .whitespaces).isEmpty
            && !recipientName.trimmingCharacters(in: .whitespaces).isEmpty
            && !line1.trimmingCharacters(in: .whitespaces).isEmpty
            && !city.trimmingCharacters(in: .whitespaces).isEmpty
            && !postalCode.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Label") {
                    TextField("Home, Office, etc.", text: $label)
                }
                Section("Recipient") {
                    TextField("Full name", text: $recipientName)
                }
                Section("Address") {
                    TextField("Street address", text: $line1)
                    TextField("Apt, suite, etc. (optional)", text: $line2)
                    TextField("City", text: $city)
                    TextField("State", text: $state)
                    TextField("Postal code", text: $postalCode)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Country", text: $country)
                }
            }
            .navigationTitle("Add Address")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        model.addAddress(
                            label: label,
                            recipientName: recipientName,
                            line1: line1,
                            line2: line2,
                            city: city,
                            state: state,
                            postalCode: postalCode,
                            country: country
                        )
                        dismiss()
                    }
                    .disabled(!canSubmit)
                    .fontWeight(.semibold)
                }
            }
        }
        .tint(Brand.seal)
    }
}
