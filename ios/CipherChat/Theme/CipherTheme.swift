import SwiftUI

/// Strict-polarity Light (8) & Dark (11) theme spec matching Android ThemeManager.kt.
struct CipherThemeSpec: Identifiable, Hashable {
    let id: String
    let displayName: String
    let category: String // "Light" or "Dark"
    let isDark: Bool
    let bgGradientStart: Color
    let bgGradientEnd: Color
    let surface: Color
    let cardSurface: Color
    let surface2: Color
    let activePill: Color
    let onSurface: Color
    let onSurfaceVariant: Color
    let divider: Color
    let primary: Color
    let accentGradientStart: Color
    let accentGradientEnd: Color
    let onPrimary: Color
    let bubbleSentStart: Color
    let bubbleSentEnd: Color
    let bubbleSentText: Color
    let bubbleSentMeta: Color
    let bubbleReceived: Color
    let bubbleReceivedText: Color
    let bubbleReceivedMeta: Color

    var backgroundGradient: LinearGradient {
        LinearGradient(colors: [bgGradientStart, bgGradientEnd], startPoint: .top, endPoint: .bottom)
    }

    var accentGradient: LinearGradient {
        LinearGradient(colors: [accentGradientStart, accentGradientEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var sentBubbleGradient: LinearGradient {
        LinearGradient(colors: [bubbleSentStart, bubbleSentEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var colorScheme: ColorScheme { isDark ? .dark : .light }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

enum CipherThemes {
    static let all: [CipherThemeSpec] = [
        // ── LIGHT (8) ──
        CipherThemeSpec(
            id: "porcelain_white", displayName: "Cipher Daylight", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#F4F6FC"), bgGradientEnd: Color(hex: "#E9EEF9"),
            surface: Color(hex: "#F8FAFF"), cardSurface: .white, surface2: Color(hex: "#E8EDF9"), activePill: Color(hex: "#DAE3FF"),
            onSurface: Color(hex: "#18233A"), onSurfaceVariant: Color(hex: "#50617D"), divider: Color(hex: "#D5DDED"),
            primary: Color(hex: "#4057B8"), accentGradientStart: Color(hex: "#4B63CE"), accentGradientEnd: Color(hex: "#6448BA"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#445BC5"), bubbleSentEnd: Color(hex: "#5C43AF"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E1E5FF"),
            bubbleReceived: .white, bubbleReceivedText: Color(hex: "#18233A"), bubbleReceivedMeta: Color(hex: "#50617D")
        ),
        CipherThemeSpec(
            id: "whatsapp_light", displayName: "Daylight Emerald", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#F3F7F4"), bgGradientEnd: Color(hex: "#E7F0EA"),
            surface: Color(hex: "#FFFFFF"), cardSurface: Color(hex: "#FFFFFF"), surface2: Color(hex: "#EAF2EC"), activePill: Color(hex: "#CEF0DC"),
            onSurface: Color(hex: "#0B2418"), onSurfaceVariant: Color(hex: "#3B5949"), divider: Color(hex: "#D5E3DA"),
            primary: Color(hex: "#008069"), accentGradientStart: Color(hex: "#10B981"), accentGradientEnd: Color(hex: "#008069"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#008069"), bubbleSentEnd: Color(hex: "#006B58"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#FFFFFF"), bubbleReceivedText: Color(hex: "#0B2418"), bubbleReceivedMeta: Color(hex: "#3B5949")
        ),
        CipherThemeSpec(
            id: "sky_light", displayName: "Sky Mist", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#F0F8FE"), bgGradientEnd: Color(hex: "#E1F1FC"),
            surface: Color(hex: "#FFFFFF"), cardSurface: Color(hex: "#FFFFFF"), surface2: Color(hex: "#E6F3FC"), activePill: Color(hex: "#CBE8FC"),
            onSurface: Color(hex: "#08273B"), onSurfaceVariant: Color(hex: "#335B75"), divider: Color(hex: "#CFE3F0"),
            primary: Color(hex: "#0369A1"), accentGradientStart: Color(hex: "#0284C7"), accentGradientEnd: Color(hex: "#075985"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#0369A1"), bubbleSentEnd: Color(hex: "#075985"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#FFFFFF"), bubbleReceivedText: Color(hex: "#08273B"), bubbleReceivedMeta: Color(hex: "#335B75")
        ),
        CipherThemeSpec(
            id: "blush_light", displayName: "Blush Quartz", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#FFF5F8"), bgGradientEnd: Color(hex: "#FBE8F0"),
            surface: Color(hex: "#FFFFFF"), cardSurface: Color(hex: "#FFFFFF"), surface2: Color(hex: "#FCECF2"), activePill: Color(hex: "#F8D4E4"),
            onSurface: Color(hex: "#3B0D22"), onSurfaceVariant: Color(hex: "#703A52"), divider: Color(hex: "#F0D3DF"),
            primary: Color(hex: "#DB2777"), accentGradientStart: Color(hex: "#EC4899"), accentGradientEnd: Color(hex: "#BE185D"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#DB2777"), bubbleSentEnd: Color(hex: "#BE185D"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#FFFFFF"), bubbleReceivedText: Color(hex: "#3B0D22"), bubbleReceivedMeta: Color(hex: "#703A52")
        ),
        CipherThemeSpec(
            id: "lavender_light", displayName: "Soft Lavender", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#F7F4FF"), bgGradientEnd: Color(hex: "#ECE6FF"),
            surface: Color(hex: "#FFFFFF"), cardSurface: Color(hex: "#FFFFFF"), surface2: Color(hex: "#EFEAFF"), activePill: Color(hex: "#DED3FF"),
            onSurface: Color(hex: "#1F1040"), onSurfaceVariant: Color(hex: "#533F7D"), divider: Color(hex: "#DDD5F2"),
            primary: Color(hex: "#7C3AED"), accentGradientStart: Color(hex: "#8B5CF6"), accentGradientEnd: Color(hex: "#6D28D9"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#7C3AED"), bubbleSentEnd: Color(hex: "#5B21B6"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#FFFFFF"), bubbleReceivedText: Color(hex: "#1F1040"), bubbleReceivedMeta: Color(hex: "#533F7D")
        ),
        CipherThemeSpec(
            id: "warm_ivory", displayName: "Warm Ivory", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#FBF8F3"), bgGradientEnd: Color(hex: "#F2ECE0"),
            surface: Color(hex: "#FFFFFF"), cardSurface: Color(hex: "#FFFFFF"), surface2: Color(hex: "#F4EFE6"), activePill: Color(hex: "#ECE0CA"),
            onSurface: Color(hex: "#261D12"), onSurfaceVariant: Color(hex: "#63523D"), divider: Color(hex: "#E5DCCB"),
            primary: Color(hex: "#B45309"), accentGradientStart: Color(hex: "#D97706"), accentGradientEnd: Color(hex: "#92400E"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#B45309"), bubbleSentEnd: Color(hex: "#92400E"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#FFFFFF"), bubbleReceivedText: Color(hex: "#261D12"), bubbleReceivedMeta: Color(hex: "#63523D")
        ),
        CipherThemeSpec(
            id: "sage_light", displayName: "Sage Linen", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#F3F6F2"), bgGradientEnd: Color(hex: "#E6EDE3"),
            surface: Color(hex: "#FFFFFF"), cardSurface: Color(hex: "#FFFFFF"), surface2: Color(hex: "#EAEFE8"), activePill: Color(hex: "#D2E2CD"),
            onSurface: Color(hex: "#162614"), onSurfaceVariant: Color(hex: "#435A40"), divider: Color(hex: "#D6DFD3"),
            primary: Color(hex: "#2F6F3E"), accentGradientStart: Color(hex: "#3F8F51"), accentGradientEnd: Color(hex: "#245A31"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#2F6F3E"), bubbleSentEnd: Color(hex: "#21522C"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#FFFFFF"), bubbleReceivedText: Color(hex: "#162614"), bubbleReceivedMeta: Color(hex: "#435A40")
        ),
        CipherThemeSpec(
            id: "pearl_mono", displayName: "Pearl Mono", category: "Light", isDark: false,
            bgGradientStart: Color(hex: "#F5F5F7"), bgGradientEnd: Color(hex: "#EAEAEF"),
            surface: Color(hex: "#FFFFFF"), cardSurface: Color(hex: "#FFFFFF"), surface2: Color(hex: "#EDEDEF"), activePill: Color(hex: "#D9D9E0"),
            onSurface: Color(hex: "#111113"), onSurfaceVariant: Color(hex: "#52525B"), divider: Color(hex: "#DCDCE0"),
            primary: Color(hex: "#18181B"), accentGradientStart: Color(hex: "#3F3F46"), accentGradientEnd: Color(hex: "#18181B"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#27272A"), bubbleSentEnd: Color(hex: "#18181B"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#FFFFFF"), bubbleReceivedText: Color(hex: "#111113"), bubbleReceivedMeta: Color(hex: "#52525B")
        ),

        // ── DARK (11) ──
        CipherThemeSpec(
            id: "whatsapp_dark", displayName: "Cipher Midnight", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#101725"), bgGradientEnd: Color(hex: "#0B111C"),
            surface: Color(hex: "#151E2D"), cardSurface: Color(hex: "#1A2638"), surface2: Color(hex: "#233248"), activePill: Color(hex: "#283C60"),
            onSurface: Color(hex: "#F1F5FC"), onSurfaceVariant: Color(hex: "#A7B7CE"), divider: Color(hex: "#30415A"),
            primary: Color(hex: "#A7B8FF"), accentGradientStart: Color(hex: "#566DE1"), accentGradientEnd: Color(hex: "#684CC4"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#445BC5"), bubbleSentEnd: Color(hex: "#5C43AF"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E1E5FF"),
            bubbleReceived: Color(hex: "#233248"), bubbleReceivedText: Color(hex: "#F1F5FC"), bubbleReceivedMeta: Color(hex: "#A7B7CE")
        ),
        CipherThemeSpec(
            id: "oled_black", displayName: "OLED Pure Black", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#000000"), bgGradientEnd: Color(hex: "#000000"),
            surface: Color(hex: "#0A0A0C"), cardSurface: Color(hex: "#111114"), surface2: Color(hex: "#1B1B20"), activePill: Color(hex: "#272730"),
            onSurface: .white, onSurfaceVariant: Color(hex: "#A1A1AA"), divider: Color(hex: "#222228"),
            primary: Color(hex: "#2563EB"), accentGradientStart: Color(hex: "#3B82F6"), accentGradientEnd: Color(hex: "#1D4ED8"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#2563EB"), bubbleSentEnd: Color(hex: "#1D4ED8"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#18181C"), bubbleReceivedText: Color(hex: "#F4F4F5"), bubbleReceivedMeta: Color(hex: "#A1A1AA")
        ),
        CipherThemeSpec(
            id: "midnight_sapphire", displayName: "Midnight Blue", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#070B14"), bgGradientEnd: Color(hex: "#0B1324"),
            surface: Color(hex: "#0F172A"), cardSurface: Color(hex: "#131D33"), surface2: Color(hex: "#1C2A45"), activePill: Color(hex: "#1B3766"),
            onSurface: Color(hex: "#F1F5F9"), onSurfaceVariant: Color(hex: "#9EB0CC"), divider: Color(hex: "#1E2C47"),
            primary: Color(hex: "#38BDF8"), accentGradientStart: Color(hex: "#38BDF8"), accentGradientEnd: Color(hex: "#2563EB"), onPrimary: Color(hex: "#041A2B"),
            bubbleSentStart: Color(hex: "#1D4ED8"), bubbleSentEnd: Color(hex: "#1E3A8A"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#19253E"), bubbleReceivedText: Color(hex: "#F1F5F9"), bubbleReceivedMeta: Color(hex: "#9EB0CC")
        ),
        CipherThemeSpec(
            id: "obsidian_slate", displayName: "Obsidian Slate", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#0C0F14"), bgGradientEnd: Color(hex: "#11161D"),
            surface: Color(hex: "#141922"), cardSurface: Color(hex: "#181E29"), surface2: Color(hex: "#222A38"), activePill: Color(hex: "#2C3B52"),
            onSurface: Color(hex: "#F3F6FA"), onSurfaceVariant: Color(hex: "#9AA8BD"), divider: Color(hex: "#252E3D"),
            primary: Color(hex: "#60A5FA"), accentGradientStart: Color(hex: "#60A5FA"), accentGradientEnd: Color(hex: "#3B82F6"), onPrimary: Color(hex: "#08172B"),
            bubbleSentStart: Color(hex: "#2563EB"), bubbleSentEnd: Color(hex: "#1E40AF"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#1F2633"), bubbleReceivedText: Color(hex: "#F3F6FA"), bubbleReceivedMeta: Color(hex: "#9AA8BD")
        ),
        CipherThemeSpec(
            id: "royal_amethyst", displayName: "Deep Amethyst", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#0C0714"), bgGradientEnd: Color(hex: "#150D24"),
            surface: Color(hex: "#170F26"), cardSurface: Color(hex: "#1D1330"), surface2: Color(hex: "#281B40"), activePill: Color(hex: "#3F2766"),
            onSurface: Color(hex: "#F5F0FF"), onSurfaceVariant: Color(hex: "#BBA8DE"), divider: Color(hex: "#2E204A"),
            primary: Color(hex: "#9333EA"), accentGradientStart: Color(hex: "#A855F7"), accentGradientEnd: Color(hex: "#7C3AED"), onPrimary: .white,
            bubbleSentStart: Color(hex: "#7C3AED"), bubbleSentEnd: Color(hex: "#5B21B6"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#24183B"), bubbleReceivedText: Color(hex: "#F5F0FF"), bubbleReceivedMeta: Color(hex: "#BBA8DE")
        ),
        CipherThemeSpec(
            id: "crimson_night", displayName: "Crimson Night", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#100609"), bgGradientEnd: Color(hex: "#1A0A0F"),
            surface: Color(hex: "#1C0C12"), cardSurface: Color(hex: "#241017"), surface2: Color(hex: "#301620"), activePill: Color(hex: "#521D2E"),
            onSurface: Color(hex: "#FFF1F3"), onSurfaceVariant: Color(hex: "#D9A3AE"), divider: Color(hex: "#381B25"),
            primary: Color(hex: "#FB7185"), accentGradientStart: Color(hex: "#FB7185"), accentGradientEnd: Color(hex: "#E11D48"), onPrimary: Color(hex: "#2A060F"),
            bubbleSentStart: Color(hex: "#BE123C"), bubbleSentEnd: Color(hex: "#9F1239"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#2B131C"), bubbleReceivedText: Color(hex: "#FFF1F3"), bubbleReceivedMeta: Color(hex: "#D9A3AE")
        ),
        CipherThemeSpec(
            id: "noir_gold", displayName: "Noir & Gold", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#090806"), bgGradientEnd: Color(hex: "#12100C"),
            surface: Color(hex: "#15130E"), cardSurface: Color(hex: "#1B1812"), surface2: Color(hex: "#262219"), activePill: Color(hex: "#42361A"),
            onSurface: Color(hex: "#FAF5E8"), onSurfaceVariant: Color(hex: "#C4B383"), divider: Color(hex: "#2E281D"),
            primary: Color(hex: "#EAB308"), accentGradientStart: Color(hex: "#FACC15"), accentGradientEnd: Color(hex: "#CA8A04"), onPrimary: Color(hex: "#171203"),
            bubbleSentStart: Color(hex: "#B45309"), bubbleSentEnd: Color(hex: "#92400E"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#211D15"), bubbleReceivedText: Color(hex: "#FAF5E8"), bubbleReceivedMeta: Color(hex: "#C4B383")
        ),
        CipherThemeSpec(
            id: "aurora_dark", displayName: "Aurora Teal", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#051214"), bgGradientEnd: Color(hex: "#091C21"),
            surface: Color(hex: "#0B1F24"), cardSurface: Color(hex: "#10272E"), surface2: Color(hex: "#16353E"), activePill: Color(hex: "#174C54"),
            onSurface: Color(hex: "#ECFEFF"), onSurfaceVariant: Color(hex: "#92CED4"), divider: Color(hex: "#1A3C45"),
            primary: Color(hex: "#2DD4BF"), accentGradientStart: Color(hex: "#2DD4BF"), accentGradientEnd: Color(hex: "#0D9488"), onPrimary: Color(hex: "#042220"),
            bubbleSentStart: Color(hex: "#0F766E"), bubbleSentEnd: Color(hex: "#115E59"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#143038"), bubbleReceivedText: Color(hex: "#ECFEFF"), bubbleReceivedMeta: Color(hex: "#92CED4")
        ),
        CipherThemeSpec(
            id: "sunset_dark", displayName: "Amber Dusk", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#110A08"), bgGradientEnd: Color(hex: "#1B100C"),
            surface: Color(hex: "#1D120E"), cardSurface: Color(hex: "#251712"), surface2: Color(hex: "#322019"), activePill: Color(hex: "#522E1E"),
            onSurface: Color(hex: "#FFF4EE"), onSurfaceVariant: Color(hex: "#DBB39E"), divider: Color(hex: "#3B261E"),
            primary: Color(hex: "#FB923C"), accentGradientStart: Color(hex: "#FB923C"), accentGradientEnd: Color(hex: "#EA580C"), onPrimary: Color(hex: "#260E03"),
            bubbleSentStart: Color(hex: "#C2410C"), bubbleSentEnd: Color(hex: "#9A3412"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#2E1D17"), bubbleReceivedText: Color(hex: "#FFF4EE"), bubbleReceivedMeta: Color(hex: "#DBB39E")
        ),
        CipherThemeSpec(
            id: "berry_dark", displayName: "Velvet Berry", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#110812"), bgGradientEnd: Color(hex: "#1B0D1D"),
            surface: Color(hex: "#1E0F21"), cardSurface: Color(hex: "#26142A"), surface2: Color(hex: "#331C38"), activePill: Color(hex: "#542352"),
            onSurface: Color(hex: "#FDF2FA"), onSurfaceVariant: Color(hex: "#D9A7CE"), divider: Color(hex: "#3D2142"),
            primary: Color(hex: "#E879F9"), accentGradientStart: Color(hex: "#E879F9"), accentGradientEnd: Color(hex: "#C026D3"), onPrimary: Color(hex: "#26062B"),
            bubbleSentStart: Color(hex: "#A21CAF"), bubbleSentEnd: Color(hex: "#86198F"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#2F1833"), bubbleReceivedText: Color(hex: "#FDF2FA"), bubbleReceivedMeta: Color(hex: "#D9A7CE")
        ),
        CipherThemeSpec(
            id: "carbon_mono", displayName: "Carbon Mono", category: "Dark", isDark: true,
            bgGradientStart: Color(hex: "#0B0B0D"), bgGradientEnd: Color(hex: "#111114"),
            surface: Color(hex: "#141417"), cardSurface: Color(hex: "#1A1A1E"), surface2: Color(hex: "#242429"), activePill: Color(hex: "#35353D"),
            onSurface: Color(hex: "#F4F4F5"), onSurfaceVariant: Color(hex: "#A1A1AA"), divider: Color(hex: "#27272C"),
            primary: Color(hex: "#E4E4E7"), accentGradientStart: Color(hex: "#F4F4F5"), accentGradientEnd: Color(hex: "#A1A1AA"), onPrimary: Color(hex: "#09090B"),
            bubbleSentStart: Color(hex: "#3F3F46"), bubbleSentEnd: Color(hex: "#27272A"), bubbleSentText: .white, bubbleSentMeta: Color(hex: "#E6FFFFFF"),
            bubbleReceived: Color(hex: "#1E1E22"), bubbleReceivedText: Color(hex: "#F4F4F5"), bubbleReceivedMeta: Color(hex: "#A1A1AA")
        )
    ]

    static func theme(forId id: String) -> CipherThemeSpec {
        all.first(where: { $0.id == id }) ?? all.first(where: { $0.id == "whatsapp_dark" })!
    }
}
