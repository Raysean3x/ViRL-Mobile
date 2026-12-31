import SwiftUI

private struct Attribution {
    let name: String
    let text: [String]
}

private let soundAttributions: [Attribution] = [
    Attribution(
        name: "Bad chili fart",
        text: [
            "Bad Chili Fart.wav by deleted_user_1391979",
            "-- https://freesound.org/s/94989/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "Boing",
        text: [
            "Boing.wav by juskiddink",
            "-- https://freesound.org/s/140867/",
            "-- License: Attribution 4.0",
        ]
    ),
    Attribution(
        name: "Cash register",
        text: [
            "Cash Register by kiddpark",
            "-- https://freesound.org/s/201159/",
            "-- License: Attribution 4.0",
        ]
    ),
    Attribution(
        name: "Coin dropping",
        text: [
            "Coin dropping.wav by Jace",
            "-- https://freesound.org/s/17502/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "Dingaling",
        text: [
            "dingaling by morrisjm",
            "-- https://freesound.org/s/268756/",
            "-- License: Attribution 4.0",
        ]
    ),
    Attribution(
        name: "Fart",
        text: [
            "FART.aif by Manicciola",
            "-- https://freesound.org/s/121783/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "Fart 2",
        text: [
            "Fart sound.wav by aditwayer",
            "-- https://freesound.org/s/520671/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "Level up",
        text: [
            "320655__rhodesmas__level-up-01.mp3 by shinephoenixstormcrow",
            "-- https://freesound.org/s/337049/",
            "-- License: Attribution 3.0",
        ]
    ),
    Attribution(
        name: "Notification",
        text: [
            "Message Notification 4 by AnthonyRox",
            "-- https://freesound.org/s/740423/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "Notification 2",
        text: [
            "notification2-freesound.wav by Thoribass",
            "-- https://freesound.org/s/254819/",
            "-- License: Attribution 4.0",
        ]
    ),
    Attribution(
        name: "Nya",
        text: [
            "Nya.wav by Mike_bes",
            "-- https://freesound.org/s/336012/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "Perfect fart",
        text: [
            "perfect-fart.mp3 by TV_LING",
            "-- https://freesound.org/s/523467/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "SFX magic",
        text: [
            "SFX Magic by renatalmar",
            "-- https://freesound.org/s/264981/",
            "-- License: Creative Commons 0",
        ]
    ),
    Attribution(
        name: "Silence",
        text: [
            "C0000_silence5sec.mp3 by thanvannispen",
            "-- https://freesound.org/s/107061/",
            "-- License: Attribution 4.0",
        ]
    ),
    Attribution(
        name: "Whoosh",
        text: [
            "Whoosh by qubodup",
            "-- https://freesound.org/s/60013/",
            "-- License: Creative Commons 0",
        ]
    ),
]

private let imageAttributions: [Attribution] = [
    Attribution(
        name: "-100",
        text: [
            "Credit Richie Velasquez ",
            "https://www.deladeso.com/",
        ]
    ),
]

private struct AboutAttributionsSoundsSettingsView: View {
    var body: some View {
        ScrollView {
            HStack {
                LazyVStack(alignment: .leading) {
                    ForEach(soundAttributions, id: \.name) { attribution in
                        Text(attribution.name)
                            .font(.title2)
                            .padding(.top)
                        VStack(alignment: .leading) {
                            ForEach(attribution.text, id: \.self) { line in
                                Text(line)
                            }
                        }
                        .padding([.top, .leading], 5)
                    }
                    Spacer()
                }
                .padding()
                Spacer()
            }
        }
        .navigationTitle("Sounds")
    }
}

private struct AboutAttributionsImagesSettingsView: View {
    var body: some View {
        ScrollView {
            HStack {
                LazyVStack(alignment: .leading) {
                    ForEach(imageAttributions, id: \.name) { attribution in
                        Text(attribution.name)
                            .font(.title2)
                            .padding(.top)
                        VStack(alignment: .leading) {
                            ForEach(attribution.text, id: \.self) { line in
                                Text(line)
                            }
                        }
                        .padding([.top, .leading], 5)
                    }
                    Spacer()
                }
                .padding()
                Spacer()
            }
        }
        .navigationTitle("Images")
    }
}

private let codeAttributions: [Attribution] = [
    Attribution(
        name: "RNNoise and nnnoiseless",
        text: [
            "https://github.com/jneem/nnnoiseless",
            "https://github.com/xiph/rnnoise",
            "-- Copyright (c) 2020, Joe Neeman",
            "-- Copyright (c) 2017, Mozilla",
            "-- Copyright (c) 2007-2017, Jean-Marc Valin",
            "-- Copyright (c) 2005-2017, Xiph.Org Foundation",
            "-- Copyright (c) 2003-2004, Mark Borgerding",
            "-- License: BSD 3-Clause",
            """
            Redistribution and use in source and binary forms, with or without modification, are \
            permitted provided that the following conditions are met:
            """,
            """
            - Redistributions of source code must retain the above copyright notice, this list of \
            conditions and the following disclaimer.
            """,
            """
            - Redistributions in binary form must reproduce the above copyright notice, this list \
            of conditions and the following disclaimer in the documentation and/or other materials \
            provided with the distribution.
            """,
            """
            - Neither the name of the Xiph.Org Foundation nor the names of its contributors may be \
            used to endorse or promote products derived from this software without specific prior \
            written permission.
            """,
            """
            THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS ``AS IS'' AND ANY \
            EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES \
            OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT \
            SHALL THE FOUNDATION OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, \
            SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, \
            PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR \
            BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN \
            CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY \
            WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH \
            DAMAGE.
            """,
        ]
    ),
    Attribution(
        name: "davey",
        text: [
            "https://github.com/Snazzah/davey",
            "-- Copyright (c) 2025 Snazzah",
            "-- License: MIT",
        ]
    ),
    Attribution(
        name: "OpenMLS and RustCrypto",
        text: [
            "https://github.com/openmls/openmls",
            "https://github.com/RustCrypto",
            "-- License: MIT",
        ]
    ),
    Attribution(
        name: "om6-ble-protocol",
        text: [
            "Osmo Mobile 6 Bluetooth protocol",
            "Copyright (c) 2026 BlushTTV",
            "-- https://github.com/BlushTTV/om6-ble-protocol",
            "-- License: MIT",
        ]
    ),
    Attribution(
        name: "om7-tracker",
        text: [
            "Gimbal speed command and follow tuning",
            "Copyright (c) 2026 K. Lochan",
            "-- https://github.com/lochan28/om7-tracker",
            "-- License: MIT",
        ]
    ),
]

private struct AboutAttributionsCodeSettingsView: View {
    var body: some View {
        Form {
            ForEach(codeAttributions, id: \.name) { attribution in
                Section {
                    ForEach(attribution.text, id: \.self) { line in
                        Text(line)
                    }
                } header: {
                    Text(attribution.name)
                }
            }
        }
        .navigationTitle("Code")
    }
}

struct AboutAttributionsSettingsView: View {
    var body: some View {
        Form {
            NavigationLink {
                AboutAttributionsSoundsSettingsView()
            } label: {
                Text("Sounds")
            }
            NavigationLink {
                AboutAttributionsImagesSettingsView()
            } label: {
                Text("Images")
            }
            NavigationLink {
                AboutAttributionsCodeSettingsView()
            } label: {
                Text("Code")
            }
        }
        .navigationTitle("Attributions")
    }
}
