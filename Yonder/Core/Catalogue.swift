import Foundation

/// The storefronts we operate. Each destination is a small, hand-curated
/// catalogue sold through the same Yonder-run merchant — no database, no
/// live merchant discovery. A destination with no `Catalogue` entry here
/// simply isn't offered; the planner can only ever pick a real, priced item.
///
/// Every `localNote` is the curation layer: one specific thing a first-time
/// visitor would not know, and that a generic travel article does not say.
/// Honesty check for whoever edits this file: if a note could describe any
/// city, it isn't specific enough to belong here.
struct Catalogue: Sendable {
    let destination: Destination
    let items: [CatalogueItem]

    func item(id: String) -> CatalogueItem? {
        items.first { $0.id == id }
    }

    /// Valid SKU ids — the planner's JSON schema locks its output to this set.
    var validIDs: Set<String> { Set(items.map(\.id)) }

    /// The cheapest combination that still satisfies the item-count rule —
    /// used to tell honestly whether *any* plan can fit a given cap before
    /// ever asking the planner to try (see TripViewModel.runPlanningLoop).
    func cheapestFeasibleTotal(itemCountRange: ClosedRange<Int>) -> Money {
        var best: Money?
        for count in itemCountRange {
            for combo in items.combinations(ofCount: count) {
                let total = combo.reduce(Money.zero) { $0 + $1.price }
                if best == nil || total < best! { best = total }
            }
        }
        return best ?? .zero
    }

    // MARK: - All destinations

    static let all: [Catalogue] = [.yogyakarta, .ubud, .bandung]

    static func catalogue(for destinationID: String) -> Catalogue? {
        all.first { $0.destination.id == destinationID }
    }

    // MARK: - Yogyakarta

    static let yogyakarta = Catalogue(
        destination: Destination(
            id: "yogyakarta",
            city: "Yogyakarta",
            country: "Indonesia",
            tagline: "Merapi's slopes, royal silver quarters, and Prambanan at dusk."
        ),
        items: [
        CatalogueItem(
            id: "stay_kaliurang_homestay",
            title: "Kaliurang homestay",
            kind: .stay,
            price: Money(dollars: 40),
            durationMinutes: 12 * 60,
            earliestStart: 14 * 60,          // check-in 14:00
            latestBoundary: 24 * 60,
            spansOvernight: true,
            localNote: "Up on the Merapi slope — cold enough at night that the family leaves a thermos of ginger tea outside your door.",
            tags: [.nature, .slow],
            latitude: -7.5952,
            longitude: 110.4271
        ),
        CatalogueItem(
            id: "act_merapi_jeep_sunrise",
            title: "Merapi jeep sunrise",
            kind: .activity,
            price: Money(dollars: 50),
            durationMinutes: 4 * 60,
            earliestStart: 4 * 60,           // leaves 04:00
            latestBoundary: 9 * 60,
            spansOvernight: false,
            localNote: "Leaves at 04:00 because the summit clouds over by 07:30 — the later departures sell the same route with no view.",
            tags: [.nature],
            latitude: -7.5850,
            longitude: 110.4460
        ),
        CatalogueItem(
            id: "trn_scooter_24h",
            title: "Scooter rental, 24h",
            kind: .transport,
            price: Money(dollars: 30),
            durationMinutes: 24 * 60,
            earliestStart: 7 * 60,
            latestBoundary: 24 * 60,
            spansOvernight: true,
            localNote: "Ask for the one with the taller windscreen — the Kaliurang road is a long descent and it rains most afternoons.",
            tags: [.nature, .slow, .culture],
            latitude: -7.5958,
            longitude: 110.4278
        ),
        CatalogueItem(
            id: "act_kotagede_silver",
            title: "Kotagede silver workshop",
            kind: .activity,
            price: Money(dollars: 25),
            durationMinutes: 3 * 60,
            earliestStart: 9 * 60,
            latestBoundary: 17 * 60,
            spansOvernight: false,
            localNote: "The old royal silver quarter. Go on a weekday — the workshops that still hand-file are closed when the tour buses come.",
            tags: [.culture, .slow],
            latitude: -7.8267,
            longitude: 110.3948
        ),
        CatalogueItem(
            id: "act_prambanan_dusk",
            title: "Prambanan at dusk",
            kind: .activity,
            price: Money(dollars: 35),
            durationMinutes: 3 * 60,
            earliestStart: 15 * 60,
            latestBoundary: 20 * 60,
            spansOvernight: false,
            localNote: "Enter after 16:00 — the stone holds the day's heat and the crowds thin out an hour before closing.",
            tags: [.culture],
            latitude: -7.7520,
            longitude: 110.4915
        )
    ])

    // MARK: - Ubud, Bali
    //
    // NOTE ON EPISTEMIC STATUS: these `localNote` lines were synthesized for
    // this exercise, the same way the original Yogyakarta ones were — they
    // read like specific local knowledge but have not been fact-checked
    // against a real guide. Before this destination is used in the actual
    // submission demo, either verify each note or replace it with something
    // sourced. Presenting unverified notes as authoritative local curation
    // would undercut the exact claim this catalogue exists to make.

    static let ubud = Catalogue(
        destination: Destination(
            id: "ubud",
            city: "Ubud",
            country: "Indonesia",
            tagline: "Rice terraces, family compounds, and a slower Bali."
        ),
        items: [
        CatalogueItem(
            id: "stay_ubud_ricefield_homestay",
            title: "Rice-terrace homestay, Ubud",
            kind: .stay,
            price: Money(dollars: 45),
            durationMinutes: 12 * 60,
            earliestStart: 14 * 60,
            latestBoundary: 24 * 60,
            spansOvernight: true,
            localNote: "The family runs a working subak irrigation channel behind the rooms — ask before swimming, it's still feeding the terrace below.",
            tags: [.nature, .slow],
            latitude: -8.5069,
            longitude: 115.2625
        ),
        CatalogueItem(
            id: "act_ubud_tegalalang_sunrise",
            title: "Tegalalang sunrise trek",
            kind: .activity,
            price: Money(dollars: 35),
            durationMinutes: 3 * 60,
            earliestStart: 5 * 60 + 30,
            latestBoundary: 9 * 60,
            spansOvernight: false,
            localNote: "Public transport doesn't run this early — the 05:30 departure beats the tour buses that fill the terrace viewpoint by 8.",
            tags: [.nature],
            latitude: -8.4313,
            longitude: 115.2789
        ),
        CatalogueItem(
            id: "act_ubud_cooking_class",
            title: "Family-compound cooking class",
            kind: .activity,
            price: Money(dollars: 30),
            durationMinutes: 3 * 60,
            earliestStart: 10 * 60,
            latestBoundary: 15 * 60,
            spansOvernight: false,
            localNote: "You harvest the greens from the family's own garden first — the recipe changes slightly depending on what's ripe that week.",
            tags: [.food, .slow],
            latitude: -8.5100,
            longitude: 115.2620
        ),
        CatalogueItem(
            id: "trn_ubud_scooter_24h",
            title: "Scooter rental, 24h",
            kind: .transport,
            price: Money(dollars: 20),
            durationMinutes: 24 * 60,
            earliestStart: 7 * 60,
            latestBoundary: 24 * 60,
            spansOvernight: true,
            localNote: "Monkey Forest Road seizes up by 10am — a scooter lets you cut through the rice-field back lanes instead.",
            tags: [.nature, .slow],
            latitude: -8.5095,
            longitude: 115.2610
        ),
        CatalogueItem(
            id: "act_ubud_legong_dance",
            title: "Legong dance, village stage",
            kind: .activity,
            price: Money(dollars: 20),
            durationMinutes: 90,
            earliestStart: 19 * 60,
            latestBoundary: 21 * 60,
            spansOvernight: false,
            localNote: "The village rotates which troupe performs by season — ask at the door, the skill level varies more than the ticket price suggests.",
            tags: [.culture, .slow],
            latitude: -8.5063,
            longitude: 115.2601
        )
    ])

    // MARK: - Bandung
    //
    // Same epistemic caveat as Ubud above: synthesized for this exercise,
    // not yet verified by anyone with real local knowledge of Bandung.

    static let bandung = Catalogue(
        destination: Destination(
            id: "bandung",
            city: "Bandung",
            country: "Indonesia",
            tagline: "Volcanic highlands and art-deco streets, a few hours from Jakarta."
        ),
        items: [
        CatalogueItem(
            id: "stay_bandung_lembang_guesthouse",
            title: "Lembang highland guesthouse",
            kind: .stay,
            price: Money(dollars: 35),
            durationMinutes: 12 * 60,
            earliestStart: 14 * 60,
            latestBoundary: 24 * 60,
            spansOvernight: true,
            localNote: "Nights get cold enough here that most rooms have no AC by design — the guesthouse leaves a wool blanket folded at the foot of the bed instead.",
            tags: [.nature, .slow],
            latitude: -6.8168,
            longitude: 107.6178
        ),
        CatalogueItem(
            id: "act_bandung_tangkuban_sunrise",
            title: "Tangkuban Perahu crater sunrise",
            kind: .activity,
            price: Money(dollars: 30),
            durationMinutes: 3 * 60,
            earliestStart: 5 * 60,
            latestBoundary: 9 * 60,
            spansOvernight: false,
            localNote: "The crater rim closes to cars after 9am on weekends for crowd control — the early departure isn't just for the light.",
            tags: [.nature],
            latitude: -6.7597,
            longitude: 107.6098
        ),
        CatalogueItem(
            id: "act_bandung_angklung_show",
            title: "Saung Angklung Udjo bamboo music show",
            kind: .activity,
            price: Money(dollars: 18),
            durationMinutes: 2 * 60,
            earliestStart: 15 * 60,
            latestBoundary: 17 * 60,
            spansOvernight: false,
            localNote: "Kids from the surrounding kampung perform the opening set, not professionals — it's the reason locals still bring their own children.",
            tags: [.culture],
            latitude: -6.8846,
            longitude: 107.6494
        ),
        CatalogueItem(
            id: "trn_bandung_motorbike_24h",
            title: "Motorbike rental, 24h",
            kind: .transport,
            price: Money(dollars: 18),
            durationMinutes: 24 * 60,
            earliestStart: 7 * 60,
            latestBoundary: 24 * 60,
            spansOvernight: true,
            localNote: "Bandung's toll roads ban motorbikes entirely — this is strictly for the hill roads north of the city, not a way into downtown.",
            tags: [.nature, .slow],
            latitude: -6.9147,
            longitude: 107.6098
        ),
        CatalogueItem(
            id: "act_bandung_braga_walk",
            title: "Braga Street heritage walk & coffee crawl",
            kind: .activity,
            price: Money(dollars: 15),
            durationMinutes: 150,
            earliestStart: 9 * 60,
            latestBoundary: 12 * 60,
            spansOvernight: false,
            localNote: "Most of the art-deco facades on Braga are unmarked — the walk only makes sense with someone pointing out which building was what.",
            tags: [.culture, .food, .slow],
            latitude: -6.9184,
            longitude: 107.6098
        )
    ])
}

// MARK: - Tiny combinations helper (each catalogue is 5 items, brute force is fine)

private extension Array {
    func combinations(ofCount count: Int) -> [[Element]] {
        guard count > 0 else { return [[]] }
        guard let first = self.first else { return [] }
        let rest = Array(self.dropFirst())
        let withFirst = rest.combinations(ofCount: count - 1).map { [first] + $0 }
        let withoutFirst = rest.combinations(ofCount: count)
        return withFirst + withoutFirst
    }
}
