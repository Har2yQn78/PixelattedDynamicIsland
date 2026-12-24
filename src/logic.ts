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
    if (raw === 'bottom-left' || raw === 'bottom-right') return 'bottom'
    return ['bottom','left','right'].includes(raw) ? raw : 'top'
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

export function minimal(enabled: boolean, expanded: boolean, permission: boolean, alarm: boolean): boolean {
    return enabled && !expanded && !permission && !alarm
}
export function theme(raw: string) {
    switch (raw) {
        case 'frost': return {
            suffix:'-frost', base:'#0b1831', key:'#152c51', hover:'#23477a', edge:'#77baff',
            line:'#37567f', text:'#ffffff', muted:'#bed8ff', accent:'#a2d9ff', hot:'#185bbc',
            inset:'#060e21', peak:'#ffffff', warning:'#ff987f'
        }
        case 'grove': return {
            suffix:'-grove', base:'#0b211e', key:'#153932', hover:'#245348', edge:'#67c59c',
            line:'#366658', text:'#edffe5', muted:'#b6dbbb', accent:'#a2efb0', hot:'#21644d',
            inset:'#061510', peak:'#ffdf77', warning:'#ff916a'
        }
        case 'iris': return {
            suffix:'-iris', base:'#1c122e', key:'#35204c', hover:'#503661', edge:'#bf95ff',
            line:'#634282', text:'#fff1ff', muted:'#dbbfea', accent:'#edbafa', hot:'#713aaa',
            inset:'#120923', peak:'#ff83ad', warning:'#ff967e'
        }
        default: return {
            suffix:'', base:'#17131f', key:'#2d2535', hover:'#493343', edge:'#c7924a',
            line:'#60414a', text:'#fff0cb', muted:'#d1b3ac', accent:'#f7c36e', hot:'#942d3e',
            inset:'#100f1a', peak:'#df5f51', warning:'#ff7963'
        }
    }
}
