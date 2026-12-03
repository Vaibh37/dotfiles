
// AER_QUICK_ACTIONS_V1

function calculate(input) {
    input = input.trim()
        .replace(/×/g, "*")
        .replace(/÷/g, "/")
        .replace(/−/g, "-");

    if (!input)
        return {ok: false, text: "Type an expression"};

    if (input.length > 160)
        return {ok: false, text: "Expression too long"};

    var t = input.match(
        /(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?|[()+\-*/%^]/g
    ) || [];

    var i = 0;

    if (t.join("") !== input.replace(/\s/g, ""))
        return {ok: false, text: "Invalid expression"};

    function atom() {
        var x = t[i++];
        if (x === "(") {
            var v = sum();
            if (t[i++] !== ")") throw 0;
            return v;
        }
        if (x === undefined || !/^[\d.]/.test(x)) throw 0;
        return Number(x);
    }

    function power() {
        var v = atom();
        if (t[i] === "^") {
            ++i;
            v = Math.pow(v, unary());
        }
        return v;
    }

    function unary() {
        if (t[i] === "+") { ++i; return unary(); }
        if (t[i] === "-") { ++i; return -unary(); }
        return power();
    }

    function product() {
        var v = unary();
        while (["*", "/", "%"].indexOf(t[i]) >= 0) {
            var op = t[i++], b = unary();
            v = op === "*" ? v*b : op === "/" ? v/b : v%b;
        }
        return v;
    }

    function sum() {
        var v = product();
        while (t[i] === "+" || t[i] === "-") {
            var op = t[i++], b = product();
            v = op === "+" ? v+b : v-b;
        }
        return v;
    }

    try {
        var n = sum();
        if (i !== t.length) throw 0;
        if (!isFinite(n))
            return {ok: false, text: "Undefined result"};
        return {ok: true, text: String(Number(n.toPrecision(15)))};
    } catch(e) {
        return {ok: false, text: "Invalid expression"};
    }
}

function action(id, name, icon, command) {
    return {
        id: "aer-action:" + id,
        name: name,
        icon: icon,
        quickAction: id,
        command: command
    };
}

function rows(query, calc, downloads) {
    var q = query.trim(), mode = q.charAt(0);
    var term = q.slice(1).trim().toLowerCase();

    if (mode === "=")
        return calc.ok ? [
            action("copy", calc.text, "accessories-calculator",
                ["wl-copy", "--", calc.text])
        ] : [];

    var list = [];

    if (mode === "@") list = [
        action("downloads", "Downloads", "folder-download",
            ["xdg-open", downloads]),
        action("github", "GitHub", "web-browser",
            ["xdg-open", "https://github.com"])
    ];

    if (mode === ">") {
        if (term === "restart confirm")
            return [
                action("reboot", "Restart system now",
                    "system-reboot", ["systemctl", "reboot"])
            ];

        list = [
            action("lock", "Lock screen",
                "system-lock-screen", ["hyprlock"]),
            action("restart", "Restart…", "system-reboot", null)
        ];
    }

    return list.filter(function(a) {
        return a.name.toLowerCase().indexOf(term) >= 0;
    });
}
