package com.vasundharasolutions.upwatch.flutter

import com.vasundharasolutions.upwatch.Breadcrumb
import com.vasundharasolutions.upwatch.BreadcrumbType
import com.vasundharasolutions.upwatch.DebugImage
import com.vasundharasolutions.upwatch.Event
import com.vasundharasolutions.upwatch.ExceptionValue
import com.vasundharasolutions.upwatch.Level
import com.vasundharasolutions.upwatch.Mechanism
import com.vasundharasolutions.upwatch.Message
import com.vasundharasolutions.upwatch.RelatedException
import com.vasundharasolutions.upwatch.StackFrame
import com.vasundharasolutions.upwatch.User

/** Turns the Dart side's messages into Upwatch SDK objects. */
internal object DartEvents {
    fun level(name: String): Level = Level.values().firstOrNull { it.name.equals(name, ignoreCase = true) } ?: Level.ERROR

    fun event(d: DartEvent): Event {
        val event = Event()
        event.platform = "dart"
        event.level = level(d.level)
        d.message?.let { event.message = Message(it) }
        d.exceptions.mapTo(event.exceptions, ::exception)
        d.mechanism?.let { m ->
            event.exceptions.firstOrNull()?.mechanism = Mechanism(m.type, m.handled, LinkedHashMap(m.data))
        }
        d.related.mapTo(event.related) { RelatedException(it.relation, it.parent.toInt(), exception(it.exception)) }
        d.debugImage?.let { i ->
            event.debugImages.add(DebugImage("dart_symbols", codeId = i.codeId, codeFile = i.codeFile, imageAddr = i.imageAddr, arch = i.arch))
        }
        event.inAppIncludes.addAll(d.inAppIncludes)
        event.inAppExcludes.addAll(d.inAppExcludes)
        event.extra.putAll(d.extra)
        if (d.flutterContext.isNotEmpty()) event.context("flutter").putAll(d.flutterContext)
        return event
    }

    private fun exception(x: DartException): ExceptionValue = ExceptionValue(
        type = x.type,
        value = x.value,
        frames = x.frames.mapTo(ArrayList()) { f ->
            StackFrame(
                module = f.module,
                function = f.function,
                filename = f.filename,
                lineno = f.lineno?.toInt(),
                inApp = f.inApp,
                packageName = f.packageName,
                instructionAddr = f.instructionAddr,
                absPath = f.absPath,
                colno = f.colno?.toInt(),
                linenoZero = f.linenoZero == true,
                platform = f.platform,
            )
        },
    )

    fun user(u: DartUser): User = User(u.id, u.email, u.username, LinkedHashMap(u.data ?: emptyMap()))

    fun breadcrumb(b: DartBreadcrumb): Breadcrumb = Breadcrumb(
        message = b.message,
        category = b.category,
        type = BreadcrumbType.values().firstOrNull { it.name.equals(b.type, ignoreCase = true) } ?: BreadcrumbType.DEFAULT,
        level = level(b.level),
        data = LinkedHashMap(b.data ?: emptyMap()),
        timestampMillis = b.timestampMillis,
    )
}
