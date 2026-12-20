package com.promocodeapp.ui.coupons

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Archive
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Share

import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import com.promocodeapp.core.model.Coupon
import com.promocodeapp.core.model.Discount
import com.promocodeapp.core.model.Money
import com.promocodeapp.core.model.Place
import com.promocodeapp.core.util.formatMedium
import com.promocodeapp.core.util.today
import com.promocodeapp.data.repository.CouponRepository
import com.promocodeapp.data.repository.PlaceRepository
import com.promocodeapp.ui.components.BarcodeImage
import com.promocodeapp.ui.components.CardSection
import com.promocodeapp.ui.components.ChipTone
import com.promocodeapp.ui.components.ConfirmDialog
import com.promocodeapp.ui.components.Perforation
import com.promocodeapp.ui.components.StatusChip
import com.promocodeapp.ui.components.expiryColor
import com.promocodeapp.ui.components.expiryShort
import com.promocodeapp.ui.components.expiryText
import com.promocodeapp.ui.components.rowDivider
import com.promocodeapp.ui.theme.Brand
import com.promocodeapp.ui.theme.CodeFamily
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.time.Clock
import java.time.LocalDate
import javax.inject.Inject

data class CouponDetailState(
    val loading: Boolean = true,
    val coupon: Coupon? = null,
    val places: List<Place> = emptyList(),
    /** Of [places], the ones you're at right now. */
    val hereIds: Set<String> = emptySet(),
    val today: LocalDate = LocalDate.now(),
)

@HiltViewModel
class CouponDetailViewModel @Inject constructor(
    private val coupons: CouponRepository,
    places: PlaceRepository,
    private val clock: Clock,
    savedState: SavedStateHandle,
) : ViewModel() {
    private val id: String = checkNotNull(savedState["id"])

    val state: StateFlow<CouponDetailState> =
        combine(coupons.observe(id), places.observeAll(), places.observeInsideIds()) { coupon, all, inside ->
            val linked = all.filter { it.id in coupon?.placeIds.orEmpty() }
            CouponDetailState(
                loading = false,
                coupon = coupon,
                // The store you're standing in goes first.
                places = linked.sortedBy { it.id !in inside },
                hereIds = inside,
                today = clock.today(),
            )
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), CouponDetailState())

    fun toggleFavorite() = update { coupons.setFavorite(it.id, !it.isFavorite) }
    fun toggleUsed() = update { coupons.setUsed(it.id, !it.isUsed) }
    fun toggleArchived() = update { coupons.setArchived(it.id, !it.isArchived) }
    fun delete() = update { coupons.delete(it.id) }

    private fun update(block: suspend (Coupon) -> Unit) {
        val coupon = state.value.coupon ?: return
        viewModelScope.launch { block(coupon) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CouponDetailScreen(
    onBack: () -> Unit,
    onEdit: (String) -> Unit,
    viewModel: CouponDetailViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val context = LocalContext.current
    var confirmDelete by remember { mutableStateOf(false) }
    val coupon = state.coupon

    // Deleted here or on another device: nothing left to show.
    LaunchedEffect(state.loading, coupon) { if (!state.loading && coupon == null) onBack() }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Coupon") },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Brand.Ground, scrolledContainerColor = Brand.Ground),
                actions = {
                    if (coupon != null) {
                        IconButton(onClick = viewModel::toggleFavorite) {
                            Icon(
                                if (coupon.isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                                if (coupon.isFavorite) "Remove from favorites" else "Add to favorites",
                                tint = if (coupon.isFavorite) Brand.Violet else Brand.Ink,
                            )
                        }
                        IconButton(onClick = { onEdit(coupon.id) }) { Icon(Icons.Default.Edit, "Edit") }
                        IconButton(onClick = { confirmDelete = true }) { Icon(Icons.Default.Delete, "Delete") }
                    }
                },
            )
        },
    ) { padding ->
        if (coupon == null) return@Scaffold
        Column(
            Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState())
                .padding(start = 16.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            CouponTicket(
                coupon = coupon,
                today = state.today,
                onCopy = { copy(context, coupon.code) },
                onShare = { share(context, coupon) },
            )

            if (state.places.isNotEmpty()) {
                CardSection {
                    state.places.forEachIndexed { i, place ->
                        val here = place.id in state.hereIds
                        Row(
                            Modifier.fillMaxWidth().rowDivider(i < state.places.lastIndex)
                                .clickable(onClickLabel = "Open in Maps") { openInMaps(context, place) }
                                .padding(vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(Icons.Default.Place, null, tint = if (here) Color(0xFF2E6B31) else Brand.Muted)
                            Column(Modifier.weight(1f).padding(start = 12.dp)) {
                                Text(place.name, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                                Text(
                                    if (here) "You're here" else place.address ?: "Open in Maps",
                                    fontSize = 13.sp,
                                    fontWeight = if (here) FontWeight.SemiBold else FontWeight.Normal,
                                    color = if (here) Color(0xFF2E6B31) else Brand.Muted,
                                    maxLines = 1,
                                )
                            }
                        }
                    }
                }
            }

            val expiry = coupon.expiry(state.today)
            val facts = buildList {
                add(Triple("Expires", coupon.expiresOn?.let { "${it.formatMedium()} · ${expiryText(expiry)}" } ?: "No expiry date", true))
                coupon.minPurchase?.let { min ->
                    val currency = (coupon.discount as? Discount.FixedAmount)?.currency ?: Money.defaultCurrencyCode()
                    add(Triple("Minimum purchase", Money.format(min, currency), false))
                }
                coupon.category?.let { add(Triple("Category", it, false)) }
                if (coupon.isUsed) add(Triple("Status", "Used", false))
                if (coupon.isArchived) add(Triple("Status", "Archived", false))
            }
            CardSection {
                facts.forEachIndexed { i, (label, value, isExpiry) ->
                    Row(
                        Modifier.fillMaxWidth().rowDivider(i < facts.lastIndex || coupon.notes != null).padding(vertical = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Text(label, Modifier.weight(1f), fontSize = 15.sp, color = Brand.Muted)
                        Text(
                            value,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                            textAlign = TextAlign.End,
                            color = if (isExpiry) expiryColor(expiry) else Brand.Ink,
                        )
                    }
                }
                coupon.notes?.let { Text(it, Modifier.padding(vertical = 12.dp), fontSize = 15.sp) }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedButton(
                    onClick = viewModel::toggleUsed,
                    modifier = Modifier.weight(1f).height(52.dp),
                    colors = ButtonDefaults.outlinedButtonColors(containerColor = Color.White, contentColor = Brand.Ink),
                ) {
                    Icon(if (coupon.isUsed) Icons.AutoMirrored.Filled.Undo else Icons.Default.Check, null, Modifier.size(20.dp))
                    Spacer(Modifier.size(8.dp))
                    Text(if (coupon.isUsed) "Mark as unused" else "Mark as used", fontWeight = FontWeight.SemiBold)
                }
                OutlinedButton(
                    onClick = viewModel::toggleArchived,
                    modifier = Modifier.height(52.dp),
                    colors = ButtonDefaults.outlinedButtonColors(containerColor = Color.White, contentColor = Brand.Ink),
                ) {
                    Icon(Icons.Default.Archive, null, Modifier.size(20.dp))
                    Spacer(Modifier.size(8.dp))
                    Text(if (coupon.isArchived) "Unarchive" else "Archive", fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }

    if (confirmDelete && coupon != null) {
        ConfirmDialog(
            title = "Delete coupon?",
            message = "The ${coupon.merchant} coupon will be removed from all your devices.",
            confirmLabel = "Delete",
            onConfirm = { confirmDelete = false; viewModel.delete() },
            onDismiss = { confirmDelete = false },
        )
    }
}

/** The coupon as the cashier sees it: violet top, tear line, then the code. */
@Composable
private fun CouponTicket(coupon: Coupon, today: LocalDate, onCopy: () -> Unit, onShare: () -> Unit) {
    val expiry = coupon.expiry(today)
    val shape = RoundedCornerShape(24.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(Color.White).border(1.dp, Brand.Line, shape)) {
        Column(
            Modifier.fillMaxWidth().background(if (coupon.isUsed || coupon.isArchived) Brand.Muted else Brand.Violet)
                .padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 22.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    coupon.merchant.uppercase(),
                    Modifier.weight(1f),
                    color = Brand.OnVioletMuted,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = 0.06.em,
                    maxLines = 1,
                )
                when {
                    coupon.isUsed -> StatusChip("Used", ChipTone.Neutral)
                    coupon.isArchived -> StatusChip("Archived", ChipTone.Neutral)
                    expiry.isExpired -> StatusChip(expiryShort(expiry, coupon.expiresOn), ChipTone.Urgent)
                    // The yellow highlight: how long you have left.
                    else -> Text(
                        expiryShort(expiry, coupon.expiresOn),
                        Modifier.clip(RoundedCornerShape(6.dp)).background(Brand.Sun).padding(horizontal = 8.dp, vertical = 3.dp),
                        color = Brand.Ink,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            }
            Text(
                coupon.discount.label(),
                color = Color.White,
                fontSize = 36.sp,
                lineHeight = 40.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.02).em,
            )
        }
        Perforation(background = Brand.Ground)
        Column(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, bottom = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            val barcode = coupon.barcode
            val format = coupon.barcodeFormat
            if (barcode != null && format != null) BarcodeImage(barcode, format)
            if (coupon.code.isNotBlank()) {
                Text(
                    coupon.code,
                    fontFamily = CodeFamily,
                    fontWeight = FontWeight.Bold,
                    fontSize = 22.sp,
                    letterSpacing = 0.12.em,
                    textAlign = TextAlign.Center,
                )
            } else {
                Text("No code needed. Show this at the till.", color = Brand.Muted, fontSize = 14.sp, textAlign = TextAlign.Center)
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (coupon.code.isNotBlank()) {
                    Button(onClick = onCopy, modifier = Modifier.weight(1f).height(52.dp)) {
                        Icon(Icons.Default.ContentCopy, "Copy code", Modifier.size(20.dp))
                        Spacer(Modifier.size(8.dp))
                        Text("Copy", fontWeight = FontWeight.SemiBold)
                    }
                }
                Button(
                    onClick = onShare,
                    modifier = Modifier.weight(1f).height(52.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Brand.VioletSoft, contentColor = Brand.VioletDeep),
                ) {
                    Icon(Icons.Default.Share, null, Modifier.size(20.dp))
                    Spacer(Modifier.size(8.dp))
                    Text("Share", fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

private fun copy(context: Context, code: String) {
    context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Promo code", code))
    // Android 13+ shows its own confirmation.
    if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.TIRAMISU) {
        Toast.makeText(context, "Code copied", Toast.LENGTH_SHORT).show()
    }
}

private fun share(context: Context, coupon: Coupon) {
    val text = buildString {
        append("${coupon.merchant}: ${coupon.discount.label()}")
        if (coupon.code.isNotBlank()) append(" with code ${coupon.code}")
        coupon.expiresOn?.let { append(" (expires ${it.formatMedium()})") }
    }
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
    context.startActivity(Intent.createChooser(send, "Share coupon"))
}

private fun openInMaps(context: Context, place: Place) {
    val uri = "geo:${place.latitude},${place.longitude}?q=${place.latitude},${place.longitude}(${android.net.Uri.encode(place.name)})".toUri()
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
}
