package com.promocodeapp.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.LocalShipping
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FloatingActionButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.promocodeapp.core.model.Discount
import com.promocodeapp.core.model.Expiry
import com.promocodeapp.ui.theme.Brand
import com.promocodeapp.ui.theme.CodeFamily
import com.promocodeapp.ui.theme.ScreenTitleStyle
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Currency
import java.util.Locale

// --- the ticket itself ---

/**
 * A rounded card with a half-circle bite out of the top and bottom edge
 * where the stub tears off, like a paper coupon.
 */
class TicketShape(private val stubWidth: Dp, private val notch: Dp = 10.dp, private val corner: Dp = 18.dp) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline = with(density) {
        val r = notch.toPx()
        val x = if (layoutDirection == LayoutDirection.Ltr) stubWidth.toPx() else size.width - stubWidth.toPx()
        val card = Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, size), CornerRadius(corner.toPx()))) }
        val bites = Path().apply {
            addOval(Rect(Offset(x, 0f), r))
            addOval(Rect(Offset(x, size.height), r))
        }
        Outline.Generic(Path.combine(PathOperation.Difference, card, bites))
    }
}

/** How the stub of a coupon reads: a small line, the big value, a small line. */
@Immutable
data class StubParts(val top: String?, val main: String?, val bottom: String, val icon: ImageVector? = null, val warm: Boolean = false)

fun Discount.stubParts(locale: Locale = Locale.getDefault()): StubParts = when (this) {
    is Discount.Percentage -> StubParts(null, "${trim(percent, locale)}%", "OFF")
    is Discount.FixedAmount -> StubParts(currencySymbol(currency, locale), trim(amount, locale), "OFF")
    Discount.BuyOneGetOne -> StubParts(null, "1+1", "FREE", warm = true)
    Discount.FreeShipping -> StubParts(null, null, "FREE SHIP", icon = Icons.Default.LocalShipping)
}

private fun trim(value: Double, locale: Locale): String =
    if (value % 1.0 == 0.0) String.format(locale, "%.0f", value) else String.format(locale, "%.1f", value)

private fun currencySymbol(code: String, locale: Locale): String =
    runCatching { Currency.getInstance(code).getSymbol(locale) }.getOrDefault(code)

private val StubWidth = 88.dp

/**
 * The coupon card used in lists: discount stub on the left, perforation,
 * then [content]. The stub reads out as the full discount label.
 */
@Composable
fun TicketCard(
    discount: Discount,
    modifier: Modifier = Modifier,
    dimmed: Boolean = false,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = remember { TicketShape(StubWidth) }
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 124.dp)
            // Lets the stub stretch to the height of whatever sits beside it.
            .height(IntrinsicSize.Min)
            .clip(shape)
            .background(Color.White)
            .border(1.dp, Brand.Line, shape)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier),
    ) {
        DiscountStub(discount, dimmed, Modifier.width(StubWidth).fillMaxHeight())
        Column(
            Modifier.weight(1f).padding(start = 14.dp, end = 4.dp, top = 6.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            content = content,
        )
    }
}

@Composable
private fun DiscountStub(discount: Discount, dimmed: Boolean, modifier: Modifier) {
    val parts = discount.stubParts()
    val warm = parts.warm && !dimmed
    val fill = when {
        dimmed -> Color(0xFFF0EEF6)
        warm -> Brand.SunSoft
        else -> Brand.VioletSoft
    }
    val dash = if (warm) Brand.SunDash else if (dimmed) Brand.Line else Brand.VioletDash
    val big = if (warm) Brand.SunDeep else if (dimmed) Brand.Muted else Brand.VioletDeep
    val small = if (warm) Brand.SunDeep else if (dimmed) Brand.Muted else Brand.VioletInk
    val label = discount.label()
    Column(
        modifier
            .background(fill)
            .drawBehind {
                val x = if (layoutDirection == LayoutDirection.Ltr) size.width - 1.dp.toPx() else 1.dp.toPx()
                drawLine(
                    dash, Offset(x, 12.dp.toPx()), Offset(x, size.height - 12.dp.toPx()),
                    strokeWidth = 2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx())),
                )
            }
            .padding(horizontal = 6.dp)
            // Screen readers (and tests) get "20% OFF" rather than three fragments.
            .clearAndSetSemantics { text = AnnotatedString(label) },
        verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        parts.top?.let { Text(it, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = small, maxLines = 1) }
        when {
            parts.icon != null -> Icon(parts.icon, null, Modifier.size(30.dp), tint = big)
            parts.main != null -> Text(
                parts.main,
                fontSize = if (parts.main.length > 4) 22.sp else 30.sp,
                lineHeight = 32.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.02).em,
                color = big,
                maxLines = 1,
            )
        }
        Text(parts.bottom, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.1.em, color = small, maxLines = 1)
    }
}

/** The promo code in a dashed, typewriter-style pill. */
@Composable
fun CodePill(code: String, modifier: Modifier = Modifier, fontSize: TextUnit = 15.sp) {
    val shape = RoundedCornerShape(8.dp)
    Text(
        code,
        modifier
            .clip(shape)
            .background(Brand.Ground)
            .drawBehind {
                drawRoundRect(
                    Brand.CodeDash, cornerRadius = CornerRadius(8.dp.toPx()),
                    style = androidx.compose.ui.graphics.drawscope.Stroke(
                        width = 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())),
                    ),
                )
            }
            .padding(horizontal = 10.dp, vertical = 5.dp),
        fontFamily = CodeFamily,
        fontWeight = FontWeight.Bold,
        fontSize = fontSize,
        letterSpacing = 0.06.em,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** A dashed line across a ticket with a bite on each side, where it tears. */
@Composable
fun Perforation(background: Color, modifier: Modifier = Modifier) {
    Box(
        modifier.fillMaxWidth().height(24.dp).drawBehind {
            val r = 12.dp.toPx()
            val y = size.height / 2
            drawLine(
                Color(0xFFD8D2EE), Offset(r + 4.dp.toPx(), y), Offset(size.width - r - 4.dp.toPx(), y),
                strokeWidth = 2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx())),
            )
            drawCircle(background, r, Offset(0f, y))
            drawCircle(background, r, Offset(size.width, y))
        },
    )
}

// --- status chips ---

enum class ChipTone(val background: Color, val content: Color) {
    Urgent(Color(0xFFFDECEA), Color(0xFFB3261E)),
    Warn(Color(0xFFFFF3DC), Color(0xFF8A5300)),
    Ok(Color(0xFFE7F3E8), Color(0xFF2E6B31)),
    Neutral(Color(0xFFF0EEF6), Color(0xFF4A4560)),
}

@Composable
fun StatusChip(text: String, tone: ChipTone, modifier: Modifier = Modifier) {
    Text(
        text,
        modifier.clip(RoundedCornerShape(6.dp)).background(tone.background).padding(horizontal = 8.dp, vertical = 3.dp),
        color = tone.content,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        maxLines = 1,
    )
}

fun expiryTone(expiry: Expiry): ChipTone = when (expiry) {
    Expiry.Never -> ChipTone.Neutral
    is Expiry.Expired, Expiry.Today -> ChipTone.Urgent
    is Expiry.InDays -> when {
        expiry.days <= 2 -> ChipTone.Urgent
        expiry.days <= 7 -> ChipTone.Warn
        else -> ChipTone.Ok
    }
}

private val ShortDate = DateTimeFormatter.ofPattern("d MMM")

/** Chip-sized expiry: "2 days left", "Until 31 Jan". */
fun expiryShort(expiry: Expiry, expiresOn: LocalDate?): String = when (expiry) {
    Expiry.Never -> "No expiry"
    is Expiry.Expired -> "Expired"
    Expiry.Today -> "Last day"
    is Expiry.InDays -> when {
        expiry.days == 1L -> "1 day left"
        expiry.days <= 7 || expiresOn == null -> "${expiry.days} days left"
        else -> "Until ${expiresOn.format(ShortDate)}"
    }
}

// --- screen furniture ---

/** Big title with a one-line summary under it, and room for round buttons. */
@Composable
fun ScreenHeader(
    title: String,
    subtitle: String?,
    modifier: Modifier = Modifier,
    actions: @Composable RowScope.() -> Unit = {},
) {
    Row(
        modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 28.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = ScreenTitleStyle, color = Brand.Ink)
            if (!subtitle.isNullOrBlank()) {
                Text(subtitle, Modifier.padding(top = 2.dp), fontSize = 14.sp, color = Brand.Muted)
            }
        }
        actions()
    }
}

/** A 48 dp white circle holding one icon. */
@Composable
fun RoundIconButton(icon: ImageVector, contentDescription: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Surface(onClick = onClick, shape = CircleShape, color = Color.White, modifier = modifier.size(48.dp)) {
        Box(contentAlignment = Alignment.Center) { Icon(icon, contentDescription, tint = Brand.Ink) }
    }
}

/** The yellow "Add …" button that floats above each list. */
@Composable
fun SunFab(text: String, onClick: () -> Unit) {
    ExtendedFloatingActionButton(
        onClick = onClick,
        icon = { Icon(Icons.Default.Add, null) },
        text = { Text(text, fontWeight = FontWeight.Bold) },
        containerColor = Brand.Sun,
        contentColor = Brand.Ink,
        shape = RoundedCornerShape(18.dp),
        elevation = FloatingActionButtonDefaults.elevation(defaultElevation = 4.dp, pressedElevation = 6.dp),
    )
}

/** White rounded block that groups rows on the tinted background. */
@Composable
fun CardSection(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Color.White).padding(horizontal = 16.dp),
        content = content,
    )
}

/** Small capitals above a [CardSection]. */
@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text.uppercase(),
        modifier.padding(horizontal = 4.dp),
        fontSize = 13.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = 0.06.em,
        color = Brand.VioletDeep,
    )
}

/** Rounded square behind a list icon. */
@Composable
fun IconTile(icon: ImageVector, background: Color, tint: Color, modifier: Modifier = Modifier, size: Dp = 40.dp) {
    Box(
        modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(background),
        contentAlignment = Alignment.Center,
    ) { Icon(icon, null, Modifier.size(size * 0.48f), tint = tint) }
}

/** A thin rule between rows inside a [CardSection]. */
fun Modifier.rowDivider(show: Boolean = true): Modifier =
    if (!show) this else drawBehind {
        drawLine(Brand.Divider, Offset(0f, size.height), Offset(size.width, size.height), strokeWidth = 1.dp.toPx())
    }
