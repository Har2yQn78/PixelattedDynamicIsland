type Activity = 'Keep' | 'Music' | 'Agents' | 'Watch' | 'Shelf' | 'Settings'
interface Signals {
    approval: boolean
    alarm: boolean
    attention: boolean
    recording: boolean
    track: boolean
    busy: boolean
    playing: boolean
    timer: boolean
    paused: boolean
}
export function activity(s: Signals): Activity {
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
export function placement(raw: string): string {
    return ['top','bottom','left','right','top-left','top-right','bottom-left','bottom-right'].includes(raw) ? raw : 'top'
}
export function nameOf(raw: string): string {
    return String(raw || '').replace(/[\x00-\x1f\x7f]/g,' ').trim().slice(0,32) || 'Knight'
}
export function duration(seconds: number): string {
    const n = Math.floor(Math.max(0, seconds || 0))
    return Math.floor(n / 60) + ':' + (n % 60 < 10 ? '0' : '') + n % 60
}
export function loopStart(position: number, a: number, b: number): number {
    return a >= 0 && b >= a + 1 && position >= b ? a : -1
}
