// Generated from src/logic.ts
.pragma library
function activity(s         )           {
    if (s.approval) return 'Agents'
    if (s.alarm) return 'Watch'
    if (s.attention) return 'Agents'
    if (s.recording) return 'Keep'
    if (s.track) return 'Music'
    if (s.busy) return 'Agents'
    if (s.playing) return 'Music'
    if (s.timer) return 'Watch'
    return s.paused ? 'Music' : 'Keep'
}
function placement(raw        )         {
    return ['top','bottom','left','right','top-left','top-right','bottom-left','bottom-right'].includes(raw) ? raw : 'top'
}
function nameOf(raw        )         {
    return String(raw || '').replace(/[\x00-\x1f\x7f]/g,' ').trim().slice(0,32) || 'Knight'
}
function duration(seconds        )         {
    const n = Math.floor(Math.max(0, seconds || 0))
    return Math.floor(n / 60) + ':' + (n % 60 < 10 ? '0' : '') + n % 60
}
function loopStart(position        , a        , b        )         {
    return a >= 0 && b >= a + 1 && position >= b ? a : -1
}
