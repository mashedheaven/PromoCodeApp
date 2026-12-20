package com.promocodeapp.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

/**
 * The coupon-ticket palette. Screens use the Material scheme where a slot
 * fits and these directly for the ticket parts Material has no name for.
 */
object Brand {
    val Ink = Color(0xFF1C1830)
    val Violet = Color(0xFF5B3FD0)
    val VioletDeep = Color(0xFF3D25A8)
    val VioletSoft = Color(0xFFECE8FB)
    val VioletDash = Color(0xFFCBC2F2)
    val VioletInk = Color(0xFF4A3F7A)
    val OnVioletMuted = Color(0xFFE4DDFF)
    val Ground = Color(0xFFF5F4FA)
    val Line = Color(0xFFE3E0EE)
    val Divider = Color(0xFFEEEBF5)
    val Muted = Color(0xFF625D74)
    val Field = Color(0xFFB9B3CC)
    val Sun = Color(0xFFFFC94D)
    val SunSoft = Color(0xFFFFF3DC)
    val SunDash = Color(0xFFF0D49A)
    val SunDeep = Color(0xFF6B4000)
    val CodeDash = Color(0xFFC4BED8)
}

/** Promo codes and member numbers read like a printed ticket. */
val CodeFamily: FontFamily = FontFamily.Monospace

private val LightColors = lightColorScheme(
    primary = Brand.Violet,
    onPrimary = Color.White,
    primaryContainer = Brand.VioletSoft,
    onPrimaryContainer = Brand.VioletDeep,
    inversePrimary = Brand.VioletDash,
    secondary = Brand.Muted,
    onSecondary = Color.White,
    // The navigation bar's selected pill.
    secondaryContainer = Brand.VioletSoft,
    onSecondaryContainer = Brand.VioletDeep,
    tertiary = Brand.SunDeep,
    onTertiary = Color.White,
    tertiaryContainer = Brand.Sun,
    onTertiaryContainer = Brand.Ink,
    background = Brand.Ground,
    onBackground = Brand.Ink,
    surface = Brand.Ground,
    onSurface = Brand.Ink,
    surfaceVariant = Color(0xFFF0EEF6),
    onSurfaceVariant = Brand.Muted,
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color.White,
    surfaceContainer = Color.White,
    surfaceContainerHigh = Color(0xFFF0EEF6),
    surfaceContainerHighest = Color(0xFFE9E6F2),
    surfaceTint = Brand.Violet,
    outline = Brand.Field,
    outlineVariant = Brand.Line,
    error = Color(0xFFB3261E),
    errorContainer = Color(0xFFFDECEA),
    onErrorContainer = Color(0xFF8C1D18),
    inverseSurface = Brand.Ink,
    inverseOnSurface = Color.White,
)

private val BrandTypography = Typography().run {
    copy(
        headlineLarge = headlineLarge.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.02).em),
        headlineMedium = headlineMedium.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.02).em),
        headlineSmall = headlineSmall.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.01).em),
        titleLarge = titleLarge.copy(fontWeight = FontWeight.SemiBold),
    )
}

/** The big screen titles ("Coupons", "Places"). */
val ScreenTitleStyle = TextStyle(fontSize = 30.sp, lineHeight = 36.sp, fontWeight = FontWeight.Bold, letterSpacing = (-0.02).em)

/** Status colours that Material's scheme has no slot for. */
@Immutable
data class StatusColors(val ok: Color, val warning: Color, val urgent: Color)

private val LightStatus = StatusColors(ok = Color(0xFF2E6B31), warning = Color(0xFF8A5300), urgent = Color(0xFFB3261E))

val LocalStatusColors = staticCompositionLocalOf { LightStatus }

/**
 * Light only for now: the ticket design has no dark variant yet, so the app
 * keeps its look whatever the system setting is.
 */
@Composable
fun PromoCodeAppTheme(content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalStatusColors provides LightStatus) {
        MaterialTheme(colorScheme = LightColors, typography = BrandTypography, content = content)
    }
}
