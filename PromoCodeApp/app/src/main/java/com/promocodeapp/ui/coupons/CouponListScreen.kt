package com.promocodeapp.ui.coupons

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.LocalOffer
import androidx.compose.material.icons.filled.NotificationsActive
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.InputChip
import androidx.compose.material3.InputChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import com.promocodeapp.core.model.Coupon
import com.promocodeapp.core.model.CouponFilter
import com.promocodeapp.core.model.CouponQuery
import com.promocodeapp.core.model.CouponSort
import com.promocodeapp.core.model.Discount
import com.promocodeapp.core.model.Expiry
import com.promocodeapp.core.model.Money
import com.promocodeapp.core.util.today
import com.promocodeapp.data.repository.CouponRepository
import com.promocodeapp.data.repository.PlaceRepository
import com.promocodeapp.ui.components.ChipTone
import com.promocodeapp.ui.components.CodePill
import com.promocodeapp.ui.components.EmptyState
import com.promocodeapp.ui.components.IconTile
import com.promocodeapp.ui.components.RoundIconButton
import com.promocodeapp.ui.components.ScreenHeader
import com.promocodeapp.ui.components.StatusChip
import com.promocodeapp.ui.components.SunFab
import com.promocodeapp.ui.components.TicketCard
import com.promocodeapp.ui.components.expiryShort
import com.promocodeapp.ui.components.expiryTone
import com.promocodeapp.ui.theme.Brand
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.time.Clock
import java.time.LocalDate
import javax.inject.Inject

data class CouponRow(val coupon: Coupon, val placeNames: List<String>, val hereNow: Boolean = false)

/** A saved place you're at right now that has coupons you can use. */
data class NearbyPlace(val id: String, val name: String, val coupons: Int)

data class CouponListState(
    val loading: Boolean = true,
    val rows: List<CouponRow> = emptyList(),
    val query: CouponQuery = CouponQuery(),
    val today: LocalDate = LocalDate.now(),
    /** Name of the place the list is narrowed to, if any. */
    val placeName: String? = null,
    val totalCoupons: Int = 0,
    val hasPlaces: Boolean = false,
    val activeCount: Int = 0,
    /** Active coupons running out within the next seven days. */
    val expiringThisWeek: Int = 0,
    val nearby: NearbyPlace? = null,
)

@HiltViewModel
class CouponListViewModel @Inject constructor(
    private val coupons: CouponRepository,
    places: PlaceRepository,
    private val clock: Clock,
    savedState: SavedStateHandle,
) : ViewModel() {

    private val query = MutableStateFlow(
        CouponQuery(
            placeId = savedState.get<String>("placeId"),
            filter = savedState.get<String>("filter")?.let { name -> CouponFilter.entries.firstOrNull { it.name == name } }
                ?: CouponFilter.ACTIVE,
        )
    )

    // One long-lived pipeline: Room pushes changes, so nothing is ever reloaded by hand.
    val state: StateFlow<CouponListState> =
        combine(coupons.observeAll(), places.observeAll(), places.observeInsideIds(), query) { all, allPlaces, inside, q ->
            val today = clock.today()
            val names = allPlaces.associate { it.id to it.name }
            val active = all.filter { it.isRedeemable(today) }
            val nearby = allPlaces.filter { it.id in inside }
                .map { p -> NearbyPlace(p.id, p.name, active.count { p.id in it.placeIds }) }
                .filter { it.coupons > 0 }
                .maxByOrNull { it.coupons }
            CouponListState(
                loading = false,
                rows = q.apply(all, today).map { c ->
                    CouponRow(c, c.placeIds.mapNotNull(names::get), hereNow = c.isRedeemable(today) && c.placeIds.any { it in inside })
                },
                query = q,
                today = today,
                placeName = q.placeId?.let(names::get),
                totalCoupons = all.size,
                hasPlaces = allPlaces.isNotEmpty(),
                activeCount = active.size,
                expiringThisWeek = active.count { c ->
                    when (val e = c.expiry(today)) {
                        Expiry.Today -> true
                        is Expiry.InDays -> e.days <= 7
                        else -> false
                    }
                },
                // Already narrowed to that place: the banner would only repeat the list.
                nearby = nearby?.takeIf { it.id != q.placeId },
            )
        }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), CouponListState())

    fun setText(text: String) = query.update { it.copy(text = text) }
    fun setFilter(filter: CouponFilter) = query.update { it.copy(filter = filter) }
    fun setSort(sort: CouponSort) = query.update { it.copy(sort = sort) }
    fun clearPlace() = query.update { it.copy(placeId = null) }
    fun showPlace(placeId: String) = query.update { it.copy(placeId = placeId, filter = CouponFilter.ACTIVE) }

    fun toggleFavorite(coupon: Coupon) {
        viewModelScope.launch { coupons.setFavorite(coupon.id, !coupon.isFavorite) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CouponListScreen(
    onOpenCoupon: (String) -> Unit,
    onAddCoupon: () -> Unit,
    onSetUpAlerts: () -> Unit,
    alertsNeedSetup: Boolean,
    viewModel: CouponListViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    var sortOpen by remember { mutableStateOf(false) }

    Scaffold(floatingActionButton = { SunFab("Add coupon", onAddCoupon) }) { padding ->
        Column(Modifier.fillMaxSize().padding(padding)) {
            ScreenHeader(
                title = "Coupons",
                subtitle = when {
                    state.loading || state.totalCoupons == 0 -> null
                    state.expiringThisWeek == 0 -> "${state.activeCount} active"
                    else -> "${state.activeCount} active · ${state.expiringThisWeek} expire this week"
                },
            ) {
                Box {
                    RoundIconButton(Icons.AutoMirrored.Filled.Sort, "Sort", onClick = { sortOpen = true })
                    DropdownMenu(expanded = sortOpen, onDismissRequest = { sortOpen = false }) {
                        CouponSort.entries.forEach { sort ->
                            DropdownMenuItem(
                                text = { Text(sort.label) },
                                leadingIcon = { RadioButton(selected = state.query.sort == sort, onClick = null) },
                                onClick = { viewModel.setSort(sort); sortOpen = false },
                            )
                        }
                    }
                }
            }
            SearchField(
                text = state.query.text,
                onChange = viewModel::setText,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp),
            )
            state.nearby?.let { place ->
                NearbyBanner(place, onShow = { viewModel.showPlace(place.id) }, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp))
            }
            LazyRow(
                contentPadding = PaddingValues(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.padding(top = 12.dp),
            ) {
                state.placeName?.let { name ->
                    item {
                        InputChip(
                            selected = true,
                            onClick = viewModel::clearPlace,
                            label = { Text(name) },
                            leadingIcon = { Icon(Icons.Default.Place, null, Modifier.size(18.dp)) },
                            trailingIcon = { Icon(Icons.Default.Clear, "Show all places", Modifier.size(18.dp)) },
                            shape = RoundedCornerShape(10.dp),
                            colors = InputChipDefaults.inputChipColors(
                                selectedContainerColor = Brand.VioletSoft,
                                selectedLabelColor = Brand.VioletDeep,
                                selectedLeadingIconColor = Brand.VioletDeep,
                                selectedTrailingIconColor = Brand.VioletDeep,
                            ),
                        )
                    }
                }
                items(CouponFilter.entries) { filter ->
                    val selected = state.query.filter == filter
                    FilterChip(
                        selected = selected,
                        onClick = { viewModel.setFilter(filter) },
                        label = { Text(filter.label, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium) },
                        shape = RoundedCornerShape(10.dp),
                        colors = FilterChipDefaults.filterChipColors(
                            containerColor = Color.White,
                            labelColor = Color(0xFF3F3A52),
                            selectedContainerColor = Brand.Ink,
                            selectedLabelColor = Color.White,
                        ),
                        border = FilterChipDefaults.filterChipBorder(
                            enabled = true,
                            selected = selected,
                            borderColor = Color(0xFFD9D5E6),
                            selectedBorderColor = Color.Transparent,
                        ),
                    )
                }
            }

            if (alertsNeedSetup && state.hasPlaces) AlertsBanner(onSetUpAlerts)

            when {
                state.loading -> Unit
                state.rows.isEmpty() -> EmptyState(
                    icon = Icons.Default.LocalOffer,
                    title = if (state.totalCoupons == 0) "No coupons yet" else "Nothing here",
                    message = when {
                        state.totalCoupons == 0 -> "Add a promo code and the stores where it works. You'll get a reminder when you're nearby."
                        state.query.text.isNotBlank() -> "No coupons match \"${state.query.text.trim()}\"."
                        else -> emptyMessage(state.query.filter)
                    },
                )
                else -> LazyColumn(
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 96.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    items(state.rows, key = { it.coupon.id }) { row ->
                        CouponCard(
                            row = row,
                            today = state.today,
                            onClick = { onOpenCoupon(row.coupon.id) },
                            onToggleFavorite = { viewModel.toggleFavorite(row.coupon) },
                        )
                    }
                }
            }
        }
    }
}

private fun emptyMessage(filter: CouponFilter) = when (filter) {
    CouponFilter.ACTIVE -> "You have no active coupons."
    CouponFilter.FAVORITES -> "Tap the heart on a coupon to keep it here."
    CouponFilter.EXPIRING_SOON -> "Nothing expires in the next week."
    CouponFilter.USED -> "Coupons you mark as used show up here."
    CouponFilter.EXPIRED -> "No expired coupons."
    CouponFilter.ARCHIVED -> "The archive is empty."
}

@Composable
private fun SearchField(text: String, onChange: (String) -> Unit, modifier: Modifier = Modifier) {
    OutlinedTextField(
        value = text,
        onValueChange = onChange,
        placeholder = { Text("Search store, code or notes") },
        leadingIcon = { Icon(Icons.Default.Search, null) },
        trailingIcon = {
            if (text.isNotEmpty()) {
                IconButton(onClick = { onChange("") }) { Icon(Icons.Default.Clear, "Clear search") }
            }
        },
        singleLine = true,
        shape = RoundedCornerShape(26.dp),
        colors = OutlinedTextFieldDefaults.colors(
            focusedContainerColor = Color.White,
            unfocusedContainerColor = Color.White,
            unfocusedBorderColor = Brand.Line,
            focusedBorderColor = Brand.Violet,
        ),
        modifier = modifier.fillMaxWidth(),
    )
}

@Composable
private fun NearbyBanner(place: NearbyPlace, onShow: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Brand.Violet)
            .padding(start = 16.dp, end = 14.dp, top = 14.dp, bottom = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        IconTile(Icons.Default.Place, Brand.Sun, Brand.Ink, size = 44.dp)
        Column(Modifier.weight(1f)) {
            Text("You're at ${place.name}", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                if (place.coupons == 1) "1 coupon works here" else "${place.coupons} coupons work here",
                color = Color(0xFFEAE4FF), fontSize = 13.sp,
            )
        }
        Surface(onClick = onShow, color = Color.White, contentColor = Brand.VioletDeep, shape = RoundedCornerShape(12.dp)) {
            Text("Show", Modifier.padding(horizontal = 14.dp, vertical = 10.dp), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun AlertsBanner(onSetUp: () -> Unit) {
    Surface(
        color = Brand.SunSoft,
        contentColor = Brand.SunDeep,
        shape = RoundedCornerShape(16.dp),
        modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp),
    ) {
        Row(Modifier.padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Default.NotificationsActive, null)
            Spacer(Modifier.width(12.dp))
            Text("Nearby alerts are off", Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
            TextButton(onClick = onSetUp) { Text("Turn on", color = Brand.VioletDeep, fontWeight = FontWeight.SemiBold) }
        }
    }
}

@Composable
fun CouponCard(row: CouponRow, today: LocalDate, onClick: () -> Unit, onToggleFavorite: () -> Unit) {
    val coupon = row.coupon
    val expiry = coupon.expiry(today)
    val retired = coupon.isUsed || coupon.isArchived
    TicketCard(coupon.discount, dimmed = retired || expiry.isExpired, onClick = onClick) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                coupon.merchant,
                Modifier.weight(1f),
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (row.hereNow) StatusChip("Here now", ChipTone.Ok)
            IconButton(onClick = onToggleFavorite) {
                Icon(
                    if (coupon.isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                    contentDescription = if (coupon.isFavorite) "Remove from favorites" else "Add to favorites",
                    tint = if (coupon.isFavorite) Brand.Violet else Brand.Muted,
                )
            }
        }
        if (coupon.code.isNotBlank()) CodePill(coupon.code)
        Row(Modifier.padding(end = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            when {
                coupon.isUsed -> StatusChip("Used", ChipTone.Neutral)
                coupon.isArchived -> StatusChip("Archived", ChipTone.Neutral)
                else -> StatusChip(expiryShort(expiry, coupon.expiresOn), expiryTone(expiry))
            }
            val meta = cardMeta(row)
            if (meta.isNotEmpty()) {
                Text(
                    meta,
                    Modifier.padding(start = 10.dp),
                    fontSize = 13.sp,
                    color = Brand.Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/** "min. S$60 · 3 places": the two things you check at the till. */
private fun cardMeta(row: CouponRow): String {
    val c = row.coupon
    val min = c.minPurchase?.let { amount ->
        val currency = (c.discount as? Discount.FixedAmount)?.currency ?: Money.defaultCurrencyCode()
        "min. ${Money.format(amount, currency)}"
    }
    val where = when (row.placeNames.size) {
        0 -> null
        1 -> row.placeNames.single()
        else -> "${row.placeNames.size} places"
    }
    return listOfNotNull(min, where).joinToString(" · ")
}
