package build.servera.app.pages.add

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import build.servera.app.model.LocalHome
import build.servera.core.APIError
import build.servera.core.SettingsPane
import build.servera.core.Tone
import build.servera.core.add.ImportWords
import build.servera.core.add.Move
import build.servera.core.add.MoveSource
import build.servera.core.add.SwitchPlan
import build.servera.core.attempt
import build.servera.core.words
import build.servera.design.CopyButton
import build.servera.design.DialogButton
import build.servera.design.DialogFrame
import build.servera.design.Dot
import build.servera.design.Inks
import build.servera.design.Kind
import build.servera.design.LocalDismiss
import build.servera.design.LocalToasts
import build.servera.design.LocalWide
import build.servera.design.Medium
import build.servera.design.PageError
import build.servera.design.Pane
import build.servera.design.Scale
import build.servera.design.SkeletonRows
import build.servera.design.Step
import build.servera.design.Switch
import build.servera.design.SwitchRow
import build.servera.design.Text
import build.servera.design.WorkButton
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.serialization.Serializable
import java.util.UUID

@Serializable private data class Cloudflare(val connected: Boolean)

/**
 * The switch before it happens (ADR 0025): what will be done, in order, with every record it changes, for all
 * environments of the move that are not here yet. It runs on the server; the panel follows it. `several`: the move has
 * several environments, so one alone is named. `rest` leaves out the one in view, which is here. One from Dokploy then
 * waits for a command, which takes the place of the steps here.
 */
@Composable
fun SwitchDialog(follow: MoveFollow, move: Move, several: Boolean, rest: Boolean) {
    var waits by remember { mutableStateOf(false) }
    if (waits) SwitchCommandDialog(follow, move.env.environmentId) else SwitchReview(follow, move, several, rest) { waits = true }
}

/** An environment that this can move. `unwell`: services that do not answer here yet; it is left out at first. */
private class Target(val id: UUID, val name: String, val move: Move, val unwell: List<String> = emptyList()) {
    val note: String? get() = if (unwell.isEmpty()) null else "${ImportWords.names(unwell)} ${if (unwell.size > 1) "are" else "is"} not online here"
}

/** The one in view first, and with it, or in its place, the others that are not here yet. */
private fun movable(follow: MoveFollow, move: Move, rest: Boolean): List<Target> {
    val others = move.along.map { Target(it.id, it.name, it.move, it.unwell) }
    val inView = Target(move.env.environmentId, follow.project.environment?.name.orEmpty(), move)
    val free = if (rest) others else listOf(inView).filter { move.env.canSwitch } + others.filter { move.domains.isNotEmpty() }
    // With none left, the plan of the one in view says what stands in the way.
    return free.ifEmpty { listOf(inView) }
}

/** `waits`: it runs, and waits for the command of the copy. */
@Composable
private fun SwitchReview(follow: MoveFollow, move: Move, several: Boolean, rest: Boolean, waits: () -> Unit) {
    val route = LocalHome.current.route
    val dismiss = LocalDismiss.current
    val toasts = LocalToasts.current
    val wide = LocalWide.current
    // While it starts them they stand still: one that has started is no longer among the rest.
    var working by remember { mutableStateOf<List<Target>?>(null) }
    // The dialog was left: nothing new is started.
    var left by remember { mutableStateOf(false) }
    DisposableEffect(Unit) { onDispose { left = true } }
    var plans by remember { mutableStateOf(emptyMap<UUID, SwitchPlan>()) }
    // Which ones go. It is settled as each comes into the list: after that only a person turns one on, so nothing moves that was not looked at.
    var picked by remember { mutableStateOf(emptyMap<UUID, Boolean>()) }
    // Once there was a choice it stays one, also when the others are gone from it meanwhile.
    var chooses by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    // What went wrong when it was pressed.
    var refused by remember { mutableStateOf<String?>(null) }
    var chosen by remember { mutableStateOf<Boolean?>(null) }
    // Off leaves out the last copy from Dokploy, where all of it is here already.
    var copy by remember { mutableStateOf(true) }
    var token by remember { mutableStateOf("") }
    // Null until it is known, and where nobody needs to know.
    var cloudflare by remember { mutableStateOf<Boolean?>(null) }

    val targets = working ?: movable(follow, move, rest)
    val latest by rememberUpdatedState(targets)
    fun blocks(one: Target) = plans[one.id]?.blocker != null
    /** Only what is not known yet, or has something in its way, and `again`: a plan that was looked at stays as it was. */
    suspend fun read(again: List<UUID> = emptyList()) {
        if (working != null) return
        val all = latest
        try {
            val new = all.filter { it.id in again || it.id !in plans || blocks(it) }.associate { it.id to follow.plan(it.id) }
            if (working != null) return
            plans = plans + new
            val blocked = all.filter(::blocks)
            if (blocked.size == all.size) refused = null else picked = picked + blocked.associate { it.id to false }
            failure = null
        } catch (e: CancellationException) { throw e } catch (e: Exception) { if (all.any { it.id !in plans }) failure = e.words }
    }
    // Another one may only be known by now.
    LaunchedEffect(targets.map { it.id }) {
        if (latest.size > 1) chooses = true
        picked = latest.associate { it.id to it.unwell.isEmpty() } + picked
        read()
    }
    // What stands in the way ends by itself, also what came up only when it was pressed.
    LaunchedEffect(targets.any(::blocks)) { while (latest.any(::blocks)) { delay(3000); read() } }

    val isRead = targets.all { it.id in plans }
    val choice = chooses || targets.size > 1
    val going = if (isRead) targets.filter { !blocks(it) && (!choice || picked[it.id] == true) } else emptyList()
    // Each environment starts with what is best for it.
    val parts = going.map { one -> plans.getValue(one.id).let { SwitchPlan.Part(one.name, it, pause = it.apps.isNotEmpty() && (chosen ?: it.pausesAtFirst(copy))) } }
    val plan = SwitchPlan.together(parts.map { it.plan })
    // Nothing can go while each of them has something in its way.
    val blocker = if (isRead && targets.all(::blocks)) plans[targets[0].id]?.blocker else null
    val notes = plan?.domains.orEmpty().any { it.note != null }
    LaunchedEffect(notes) { if (notes && cloudflare == null) cloudflare = attempt { follow.project.client.get<Cloudflare>("/settings/cloudflare") }?.connected }

    // Without a domain there is nobody to lead here: it brings the data once more.
    val leads = targets.any { it.move.domains.isNotEmpty() }
    val place = targets[0].name.takeIf { several && targets.size == 1 }
    val pause = parts.any { it.pause }
    val from = move.from
    val needsToken = plan?.needsToken(pause, owes = going.any { !it.move.env.cutover?.stopped.isNullOrEmpty() }) == true
    val steps = SwitchPlan.steps(parts, going.mapNotNull { it.move.env.lastCopyTook(from) }.maxOrNull(), copy)
    val choices = buildMap<SwitchPlan.Kind, (Boolean) -> Unit> {
        put(SwitchPlan.Kind.Pause) { chosen = it }
        if (from == MoveSource.Dokploy && plan?.copied == true) put(SwitchPlan.Kind.Copy) {
            copy = it
            // Without a copy a pause saves nothing, so it goes off too; it can still be turned on.
            if (chosen == true) chosen = null
        }
    }

    /** One that does not start leaves those before it running, and is named. */
    suspend fun begin() {
        refused = null
        working = targets
        going.zip(parts).forEachIndexed { i, (one, part) ->
            if (left) return
            try { follow.begin(part.plan, one.id, part.pause, token.said, copy) } catch (e: CancellationException) { working = null; throw e } catch (e: Exception) {
                val said = (if (targets.size > 1) "${one.name}: " else "") + e.words
                if (left) { toasts?.fail(said); return }
                refused = said
                working = null
                // The records are others by now: they are read again.
                if ((e as? APIError)?.status == 409) read(going.drop(i).map { it.id })
                return
            }
        }
        if (left) return
        if (steps.any { it.id == SwitchPlan.Kind.Command }) waits() else dismiss()
    }

    DialogFrame(if (leads) "Switch${place?.let { " $it" }.orEmpty()} to Servera" else "Copy${place?.let { " $it’s" } ?: " the"} Data a Last Time", actions = listOf({ DialogButton("Cancel", leaves = true) { left = true; dismiss() } }, {
        WorkButton(if (leads) "Switch" else if (pause) "Pause and Copy" else "Copy", Kind.Primary, if (wide) Scale.Regular else Scale.Tall, fill = !wide, enabled = plan != null && (!needsToken || token.isNotBlank())) { begin() }
    })) {
        val problem = failure
        if (blocker != null) Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            // For Dokploy it can also be something that only a person ends.
            if (from == MoveSource.Railway) Dot(Tone.Warning, busy = true)
            Text(blocker, Step.Body, ink = Inks.FgMuted)
        }
        else if (isRead) {
            val note = targets[0].note
            if (choice) Pane(modifier = Modifier.padding(bottom = 16.dp)) {
                for (one in targets) key(one.id) { SwitchRow(one.name, one in going, plans[one.id]?.blocker ?: one.note, enabled = !blocks(one)) { picked = picked + (one.id to it) } }
            } else if (note != null) Text(note, Step.Body, ink = Inks.FgMuted, modifier = Modifier.padding(bottom = 16.dp))
            if (needsToken) Column(Modifier.padding(bottom = 24.dp)) { MoveTokenField(token, from.tokenNote, from = from) { token = it } }
            if (steps.isNotEmpty()) Pane {
                steps.forEachIndexed { i, step ->
                    val on = when (step.id) { SwitchPlan.Kind.Pause -> pause; SwitchPlan.Kind.Copy -> copy; else -> true }
                    PlannedStep(i + 1, step, on, choices[step.id], cloudflare) { dismiss(); route.openSettings(SettingsPane.Domains) }
                }
            }
            refused?.let { Text(it, Step.Body, ink = Inks.Danger, modifier = Modifier.padding(top = 16.dp)) }
            if (steps.isNotEmpty()) Text("If it fails, ${from.title} goes on as before", Step.Caption, ink = Inks.FgMuted, modifier = Modifier.padding(top = 16.dp))
        } else if (problem != null) PageError(problem) { failure = null; read() }
        else SkeletonRows(4)
    }
}

@Composable
private fun PlannedStep(n: Int, step: SwitchPlan.Step, on: Boolean, choose: ((Boolean) -> Unit)?, cloudflare: Boolean?, connect: () -> Unit) {
    val faint = Modifier.alpha(if (on) 1f else 0.5f)
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 14.dp), Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f), Arrangement.spacedBy(16.dp)) {
                Text("$n", Step.Body, ink = Inks.FgSubtle, tabular = true, modifier = faint.width(10.dp))
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(step.title, Step.Body, Medium, Inks.Fg, faint)
                    step.note?.let { Text(it, Step.Caption, ink = Inks.FgMuted) }
                }
            }
            if (choose != null) Switch(on, step.title, onChange = choose)
        }
        if (step.domains.isNotEmpty()) Column(Modifier.padding(start = 26.dp), Arrangement.spacedBy(12.dp)) {
            for (d in step.domains) Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(d.hostname, Step.Body, ink = Inks.Fg)
                if (d.mode == "cloudflare") Changes(d) else Records(d)
            }
            if (step.id == SwitchPlan.Kind.Hand) CouldBeOurs(step, cloudflare, connect)
        }
    }
}

/** What changes in Cloudflare: the record there now, and the one that takes its place. */
@Composable
private fun Changes(d: SwitchPlan.Domain) {
    for (c in d.plan?.changes.orEmpty().filter { it.action != "keep" }) {
        // A record is not broken between its type and its value.
        val before = c.before?.let { "${it.type}\u00A0${it.content}" }
        val after = c.after?.let { "${it.type}\u00A0${it.content}" }
        Text(listOfNotNull(before, after).joinToString(" → ") + if (after == null) " removed" else if (before == null) " added" else "", Step.Caption, ink = Inks.FgMuted)
    }
}

/** What to enter where the domain's DNS is. */
@Composable
private fun Records(d: SwitchPlan.Domain) {
    val (muted, strong) = Inks.FgMuted.color to Inks.Fg.color
    for (r in d.records.orEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        SelectionContainer(Modifier.weight(1f, fill = false)) {
            Text(buildAnnotatedString { withStyle(SpanStyle(muted)) { append("${r.type}  ${r.name} → ") }; withStyle(SpanStyle(strong)) { append(r.value) } }, Step.Caption)
        }
        if (' ' !in r.value) CopyButton(r.value)
    }
}

/** Domains whose DNS is on Cloudflare could be changed by Servera, if it were connected. */
@Composable
private fun CouldBeOurs(step: SwitchPlan.Step, cloudflare: Boolean?, connect: () -> Unit) {
    val notes = step.domains.mapNotNull { it.note }.distinct()
    if (notes.isNotEmpty() && cloudflare == false) {
        val style = TextLinkStyles(SpanStyle(Inks.Fg.color, textDecoration = TextDecoration.Underline))
        Text(buildAnnotatedString { withLink(LinkAnnotation.Clickable("domains", style) { connect() }) { append("Connect Cloudflare") }; append(" and Servera changes the records that are there") }, Step.Caption, ink = Inks.FgMuted)
    } else for (it in notes) Text(it, Step.Caption, ink = Inks.Warning)
}
