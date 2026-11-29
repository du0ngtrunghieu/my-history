import SwiftUI
import PokerCore

struct PlayingCardView: View {
    let card: Card?
    var faceDown: Bool = false
    var fourColorDeck: Bool = true
    var width: CGFloat = 54
    var height: CGFloat = 76
    var highlightGold: Bool = false

    var body: some View {
        ZStack {
            if faceDown || card == nil {
                RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.11, green: 0.19, blue: 0.30),
                                Color(red: 0.06, green: 0.10, blue: 0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: width * 0.11, style: .continuous)
                            .strokeBorder(CasinoTheme.gold.opacity(0.45), lineWidth: 1)
                            .padding(width * 0.08)
                    )
                    .overlay(
                        Image(systemName: "suit.spade.fill")
                            .font(.system(size: width * 0.30))
                            .foregroundStyle(CasinoTheme.gold.opacity(0.35))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                    )
            } else if let card {
                let color = CasinoTheme.suitColor(card.suit, fourColorDeck: fourColorDeck)
                RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white, Color(white: 0.94)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
                            .strokeBorder(
                                highlightGold ? CasinoTheme.gold : Color.black.opacity(0.18),
                                lineWidth: highlightGold ? 2 : 0.8
                            )
                    )
                    .overlay(alignment: .topLeading) {
                        VStack(spacing: -2) {
                            Text(card.rank.displayFace)
                                .font(.system(size: width * 0.30, weight: .bold, design: .rounded))
                            Text(card.suit.symbol)
                                .font(.system(size: width * 0.25))
                        }
                        .foregroundStyle(color)
                        .padding(.leading, width * 0.09)
                        .padding(.top, width * 0.06)
                    }
                    .overlay(alignment: .center) {
                        Text(card.suit.symbol)
                            .font(.system(size: width * 0.42))
                            .foregroundStyle(color)
                            .offset(y: width * 0.08)
                    }
            }
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 2)
    }
}
