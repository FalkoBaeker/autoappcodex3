import SwiftUI
import UIKit

struct HomeView: View {

    var body: some View {
        ZStack {
            Color(hex: "0B1118").ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        topLogo

                        Text("Starte mit deinem Fahrzeug")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.top, 16)

                        Text("Füge dein Auto hinzu, um eine Bewertung und Defektanalyse zu erhalten.")
                            .multilineTextAlignment(.center)
                            .foregroundColor(.white.opacity(0.6))
                            .padding(.horizontal, 24)
                            .padding(.top, 4)

                        NavigationLink { AddVehicleView() } label: {
                            Text("Auto hinzufügen").font(.system(.headline, design: .rounded))
                        }
                        .padding(.top, 20)
                        .buttonStyle(ShinyCapsuleButtonStyle())
                        .accessibilityIdentifier("home_add_vehicle_button")

                        Spacer(minLength: 24)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
    }

    private var header: some View {
        HStack {
            Spacer().frame(width: 40) // linker Platzhalter
            Spacer() // Mitte frei — Logo steht darunter
            Spacer().frame(width: 40) // rechter Platzhalter (Fragezeichen entfernt)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var topLogo: some View {
        Group {
            if let ui = UIImage(named: "HomeLogo") {
                Image(uiImage: ui)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)
                    .accessibilityLabel("AutoApp Logo")
            } else {
                EmptyView()
            }
        }
    }

    
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { HomeView() }
            .background(Color(hex: "0B1118"))
    }
}
