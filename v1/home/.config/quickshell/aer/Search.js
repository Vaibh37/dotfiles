.pragma library

function normalize(value) {
    return String(value || "").toLowerCase().normalize("NFKD").replace(/[\u0300-\u036f]/g, "").trim();
}

function listText(value) {
    if (!value) return "";
    if (typeof value === "string") return value;
    var out = [];
    for (var i = 0; i < value.length; ++i) out.push(String(value[i]));
    return out.join(" ");
}

function scoreField(field, token) {
    if (!field) return -1;
    if (field === token) return 150;
    if (field.indexOf(token) === 0) return 115 - Math.min(25, field.length - token.length);
    var offset = field.indexOf(token);
    if (offset >= 0) return 82 - Math.min(35, offset) + (field[offset - 1] === " " ? 12 : 0);
    // Ordered subsequence, with contiguous matches favored over distant letters.
    var first = -1, last = -1, consecutive = 0, pos = 0;
    for (var j = 0; j < field.length && pos < token.length; ++j) {
        if (field[j] === token[pos]) {
            if (first < 0) first = j;
            if (last === j - 1) ++consecutive;
            last = j;
            ++pos;
        }
    }
    if (pos !== token.length) return -1;
    return Math.max(8, 38 + consecutive * 3 - (last - first - token.length + 1) - first);
}

function favoriteIndex(app, favorites) {
    var id = normalize(app.id).replace(/\.desktop$/, "");
    var name = normalize(app.name);
    for (var i = 0; i < favorites.length; ++i) {
        var f = normalize(favorites[i]).replace(/\.desktop$/, "");
        if (id === f || name === f) return i;
    }
    return -1;
}

function rank(apps, query, favorites) {
    var tokens = normalize(query).split(/\s+/).filter(function(t) { return t.length > 0; });
    var ranked = [];
    for (var i = 0; i < apps.length; ++i) {
        var app = apps[i];
        if (!app || !app.name || app.noDisplay) continue;
        var name = normalize(app.name), id = normalize(app.id), meta = normalize([app.genericName || "", listText(app.keywords), listText(app.categories), app.comment || ""].join(" "));
        var total = 0, valid = true;
        for (var k = 0; k < tokens.length; ++k) {
            var t = tokens[k];
            var a = scoreField(name, t), b = scoreField(id, t), c = scoreField(meta, t);
            // Do not treat a non-match as a valid score after weighting.
            var best = Math.max(a, b >= 0 ? Math.round(b * 0.65) : -1, c >= 0 ? Math.round(c * 0.40) : -1);
            if (best < 0) { valid = false; break; }
            total += best;
        }
        if (!valid) continue;
        var f = favoriteIndex(app, favorites);
        ranked.push({ app: app, score: total, favorite: f });
    }
    ranked.sort(function(a, b) {
        if (tokens.length && a.score !== b.score) return b.score - a.score;
        var fa = a.favorite < 0 ? 100000 : a.favorite;
        var fb = b.favorite < 0 ? 100000 : b.favorite;
        if (fa !== fb) return fa - fb;
        return a.app.name.localeCompare(b.app.name) || String(a.app.id).localeCompare(String(b.app.id));
    });
    return ranked.map(function(row) { return row.app; });
}
