// Key names originate from binding declarations, never from typed characters.
const names = { SUPER:"Super", CTRL:"Ctrl", CONTROL:"Ctrl", SHIFT:"Shift", ALT:"Alt",
    RETURN:"Enter", ESCAPE:"Esc", SPACE:"Space", TAB:"Tab", HOME:"Home", DELETE:"Del",
    BACKSPACE:"Backspace", UP:"↑", DOWN:"↓", LEFT:"←", RIGHT:"→",
    SLASH:"/", PERIOD:".", COMMA:",", XF86AUDIOMUTE:"Mute",
    "CODE:20":"−", "CODE:21":"=", "CODE:34":"[", "CODE:35":"]", "CODE:49":"`", "CODE:201":"Copilot" }

function keyName(key) {
    const k = key.trim().toUpperCase()
    if (/^CODE:1[0-9]$/.test(k)) return String((Number(k.slice(5))-9)%10)
    return names[k] || k
}
function parse(raw) {
    if (raw.length > 262144) return {}
    const rows = raw.trim().split("\n")
    const generation = rows.shift()
    if (!/^[0-9a-f]+$/i.test(generation)) return {}
    const result = {}
    rows.forEach((row, i) => {
        const sep = row.indexOf("|")
        if (sep < 1 || sep > 100 || row.length > 261) return
        const keys = row.slice(0,sep).split("+").map(keyName)
        if (!keys.includes("Super") || keys.length > 6 || keys.some(k => k.length > 14)) return
        const label = row.slice(sep+1).trim()
        if (!label) return
        const last = keys[keys.length-1]
        const side = ({"←":"left","→":"right","↑":"top","↓":"bottom"})[last] || "bottom"
        result["shortcut-cue:"+generation+":"+(i+1)] = {keys, label, side}
    })
    return result
}

const bits = {Super:1, Shift:2, Ctrl:4, Alt:8}

function indexByModifiers(catalog) {
    const groups = {}
    for (const entry of Object.values(catalog)) {
        const mask = entry.keys.slice(0,-1).reduce((m,k) => m | (bits[k] || 0),0)
        if (!groups[mask]) groups[mask] = []
        groups[mask].push({key:entry.keys[entry.keys.length-1], label:entry.label})
    }
    return groups
}

// Fold a complete 1…9 or 1…10 family only if the keys and labels agree.
function compact(group) {
    const rows = [], families = {}
    for (const item of group) {
        const m = item.label.match(/^(.+ )([1-9]|10)$/)
        if (!m || String(Number(m[2]) % 10) !== item.key) continue
        if (!families[m[1]]) families[m[1]] = []
        families[m[1]].push(item)
    }
    const merged = new Set()
    for (const prefix of Object.keys(families)) {
        const items = families[prefix]
        const n = items.length
        if (n < 4 || n > 10 || !items.every((_,i) => items.some(x => x.key === String((i+1)%10)))) continue
        for (const item of items) merged.add(item)
        rows.push({key:n === 10 ? "1–0" : "1–"+n, label:prefix+"1–"+n})
    }
    for (const item of group) {
        if (merged.has(item)) continue
        const same = rows.find(r => r.label === item.label && r.key.length + item.key.length <= 7)
        if (same) same.key += " / " + item.key
        else rows.push({key:item.key, label:item.label})
    }
    function order(s) {
        if (/^[A-Z]( |$)/.test(s)) return "1" + s
        if (/^[A-Z]/.test(s)) return "2" + s
        return "3" + s
    }
    return rows.sort((a,b) => order(a.key).localeCompare(order(b.key)))
}

function guide(groups,mask) {
    const group = groups[mask] || []
    const held = [], more = []
    for (const k of Object.keys(bits)) {
        if (mask & bits[k]) held.push(k)
        else {
            const next = groups[mask | bits[k]]
            if (next && next.length) more.push({key:k,count:next.length})
        }
    }
    return {held, more, count:group.length, rows:compact(group)}
}

function preferences(raw) {
    return {
        guide: raw?.guide !== false,
        backWord: raw?.backWord === true,
        toasts: raw?.toasts !== false,
        duration: [450,740,1400].includes(raw?.duration) ? raw.duration : 740
    }
}
