// 自定规则和访问控制的表头与数据是两张表，共用同一组列宽
function mcResizeColumns(container, name, defaults, minimums) {
    const tables = Array.from(container.querySelectorAll("table"));
    const headers = Array.from(tables[0].rows[0].cells);
    const key = "merlinclash.columns." + name;
    const columns = tables.map(table => {
        const group = document.createElement("colgroup");
        for (const width of defaults) {
            const col = document.createElement("col");
            col.style.width = width;
            group.append(col);
        }
        table.prepend(group);
        return Array.from(group.children);
    });

    function apply(widths) {
        const width = widths ? widths.reduce((sum, w) => sum + w, 0) + "px" : "100%";
        tables.forEach((table, i) => {
            table.style.width = width;
            columns[i].forEach((col, j) => {
                col.style.width = widths ? widths[j] + "px" : defaults[j];
            });
        });
    }

    function save(widths) {
        try {
            if (widths) localStorage.setItem(key, JSON.stringify(widths));
            else localStorage.removeItem(key);
        } catch (_) { /* 禁用存储时仍可拖动 */ }
    }

    try {
        const saved = JSON.parse(localStorage.getItem(key));
        if (Array.isArray(saved) && saved.length === headers.length &&
            saved.every((w, i) => Number.isFinite(w) && w >= minimums[i] && w <= 2400)) apply(saved);
    } catch (_) { /* 保留默认布局 */ }

    if (tables.length > 1) {
        tables[1].onmouseover = ({target}) => {
            if (target.matches("input[type=text], select")) {
                if (target.readOnly) return;
                target.title = target.selectedOptions ? target.selectedOptions[0]?.text || "" : target.value;
            } else if (target.matches("td") && !target.childElementCount) {
                target.title = target.textContent;
            }
        };
    }

    const measure = () => headers.map(cell => cell.getBoundingClientRect().width);
    function resize(start, i, delta) {
        const widths = start.slice();
        widths[i] = Math.max(minimums[i], Math.min(2400, start[i] + delta));
        // 先借用右侧可压缩的空间，保留勾选和操作列，空间不够再横向滚动
        let growth = widths[i] - start[i];
        for (let j = i + 1; growth > 0 && j < widths.length; j++) {
            if (!minimums[j]) continue;
            const taken = Math.min(growth, Math.max(0, widths[j] - minimums[j]));
            widths[j] -= taken;
            growth -= taken;
        }
        const minWidth = Math.max(container.clientWidth, name === "traffic" ? 850 : 0);
        const slack = minWidth - widths.reduce((sum, w) => sum + w, 0);
        if (slack > 0) widths[minimums[i + 1] ? i + 1 : i - 1] += slack;
        apply(widths);
        return widths;
    }

    headers.forEach((cell, i) => {
        if (!minimums[i]) return;
        const handle = document.createElement("span");
        handle.className = "mcColumnGrip";
        handle.tabIndex = 0;
        handle.setAttribute("role", "separator");
        handle.setAttribute("aria-orientation", "vertical");
        handle.setAttribute("aria-label", "调整" + cell.textContent.trim() + "列宽");
        handle.setAttribute("aria-valuemin", minimums[i]);
        handle.setAttribute("aria-valuemax", 2400);
        handle.onfocus = () => handle.setAttribute("aria-valuenow", Math.round(cell.getBoundingClientRect().width));
        handle.title = "拖动或用方向键调整列宽，双击或按 Home 恢复默认布局";
        const reset = () => {
            apply(null);
            save(null);
            container.scrollLeft = 0;
            handle.onfocus();
        };
        handle.ondblclick = reset;
        handle.onkeydown = event => {
            if (event.key === "Home") reset();
            else if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
                save(resize(measure(), i, event.key === "ArrowRight" ? 12 : -12));
                handle.onfocus();
            } else return;
            event.preventDefault();
        };
        handle.onpointerdown = event => {
            if (!event.isPrimary || event.button !== 0) return;
            event.preventDefault();
            const start = measure();
            const origin = event.clientX + container.scrollLeft;
            let widths;
            handle.setPointerCapture(event.pointerId);
            handle.classList.add("mcDragging");
            handle.onpointermove = move => {
                if (move.pointerId !== event.pointerId) return;
                widths = resize(start, i, move.clientX + container.scrollLeft - origin);
            };
            handle.onlostpointercapture = () => {
                handle.onpointermove = handle.onlostpointercapture = null;
                handle.classList.remove("mcDragging");
                if (widths) {
                    save(widths);
                    handle.onfocus();
                }
            };
        };
        cell.append(handle);
    });
}

// 连接列表只在窗口打开时读取，勾选后暂停刷新，避免换行误操作
const MCTraffic = (() => {
    const el = id => document.getElementById(id);
    const opened = () => el("mcTraffic").open;
    let timer, generation = 0, paused, busy, active, snapshot = [], visibleRows = [];
    const selected = new Set();
    const intervalKey = "merlinclash.traffic.interval";

    function scheduleRefresh() {
        clearTimeout(timer);
        if (!paused && opened() && !document.hidden) {
            timer = setTimeout(refresh, Number(el("mcInterval").value) * 1000);
        }
    }

    function intervalChanged() {
        try {
            localStorage.setItem(intervalKey, el("mcInterval").value);
        } catch (_) { /* 浏览器禁用存储时，仅在当前页面生效 */ }
        // 已发出的请求由本轮完成后再调度，避免大列表重复读取
        if (timer) scheduleRefresh();
    }

    async function rpc(params) {
        const response = await new Promise((resolve, reject) => $.ajax({
            url: "/_api/", type: "POST", dataType: "json", timeout: 30000,
            data: JSON.stringify({id: Date.now() % 100000000, method: "clash_traffic.sh", params, fields: ""}),
            success: r => resolve(r.result),
            error: () => reject(Error("未收到路由器响应，请刷新核对状态"))
        }));
        if (response === "busy") throw Error("正在应用配置，请稍后重试");
        if (response === "unknown") throw Error("核心正在运行，但无法确认运行配置，请查看完整报告");
        if (response === "stopped") throw Error("核心未运行，请检查详细状态");
        if (!response || response === "failed" || response === "invalid") throw Error("未能读取核心响应，请检查网络诊断");
        return response;
    }

    const decode = text => Uint8Array.from(atob(text), c => c.charCodeAt(0));
    async function readSnapshot(header, token) {
        const [, key, count, gzip] = header.split("|");
        if (!/^[a-f0-9]{32}$/.test(key) || !/^[1-9]\d*$/.test(count)) throw Error("连接列表格式无效");
        try {
            const chunks = [];
            for (let i = 0; i < Number(count); i++) {
                if (generation !== token) throw Error("已停止读取");
                chunks.push(decode(await rpc(["part", key, String(i)])));
            }
            let stream = new Blob(chunks).stream();
            if (gzip === "true") stream = stream.pipeThrough(new DecompressionStream("gzip"));
            return await new Response(stream).json();
        } finally {
            // 中断时由路由器超时清理
            rpc(["release", key]).catch(() => {});
        }
    }

    async function request(action, args = {}) {
        const token = generation;
        const raw = new TextEncoder().encode(JSON.stringify(args));
        const data = btoa(String.fromCharCode(...raw)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
        const response = await rpc([action, data]);
        let result;
        try {
            result = response.startsWith("snapshot|") ? await readSnapshot(response, token) :
                JSON.parse(new TextDecoder().decode(decode(response)));
        } catch (_) { throw Error("未能完整读取响应，请刷新重试"); }
        if (result.error) throw Error(result.error);
        return result;
    }

    function bytes(value) {
        const units = ["B", "KiB", "MiB", "GiB", "TiB"];
        let i = 0;
        while (value >= 1024 && i < units.length - 1) { value /= 1024; i++; }
        return value.toFixed(i ? 1 : 0) + " " + units[i];
    }

    function notice(text, error = false) {
        el("mcTrafficNotice").textContent = text;
        el("mcTrafficNotice").classList.toggle("mcError", error);
    }

    function single() {
        return selected.size === 1 ? selected.values().next().value : null;
    }

    function controls() {
        el("mcPause").value = paused ? "继续刷新" : "暂停刷新";
        el("mcDisconnect").disabled = busy || !selected.size;
        el("mcDisconnect").value = selected.size ? "断开所选连接 (" + selected.size + ")" : "断开所选连接";
        el("mcRoute").disabled = busy || !single()?.CanRoute || !!active;
        const all = el("mcSelectAll");
        all.disabled = busy || !visibleRows.length;
        all.checked = !!visibleRows.length && selected.size === visibleRows.length;
        all.indeterminate = selected.size > 0 && !all.checked;
        for (const input of el("mcConnections").querySelectorAll("input")) input.disabled = busy;
        for (const id of ["mcFilter", "mcOnlyIssues", "mcPause", "mcRestore", "mcApplyRoute"]) el(id).disabled = busy;
    }

    function stop() {
        clearTimeout(timer);
        generation++;
        selected.clear();
        snapshot = visibleRows = [];
        active = null;
        el("mcConnections").replaceChildren();
        el("mcRouteGroup").replaceChildren();
        el("mcRoutePicker").hidden = true;
        el("mcOverride").hidden = true;
        el("mcOnlyIssues").checked = false;
        el("mcRouteInfo").textContent = el("mcFilter").value = el("mcTrafficNotice").textContent = "";
    }

    function selectionChanged() {
        el("mcRoutePicker").hidden = true;
        if (selected.size) {
            pause(true);
            notice("已选 " + selected.size + " 条，刷新已暂停");
        } else {
            notice("已暂停刷新");
            controls();
        }
    }

    function selectAll(checked) {
        selected.clear();
        if (checked) for (const item of visibleRows) selected.add(item);
        for (const input of el("mcConnections").querySelectorAll("input")) input.checked = checked;
        selectionChanged();
    }

    // 读取固件已有的在线设备表，不把客户端名称传回控制器
    function clientNames() {
        const names = new Map();
        if (typeof clientList === "undefined" || !Array.isArray(clientList)) return names;
        for (const mac of clientList) {
            const device = clientList[mac];
            if (!device || !device.isOnline) continue;
            const name = String(device.nickName || device.name || "").trim();
            if (!name || name === mac) continue;
            for (const address of [device.ip, ...[].concat(device.ip6 || device.ipv6 || [])]) {
                if (typeof address !== "string") continue;
                for (const ip of address.split(/[ ,\n]+/)) {
                    if (ip && ip !== "offline" && ip !== name) names.set(ip.toLowerCase(), name);
                }
            }
        }
        return names;
    }

    function row(item) {
        const tr = document.createElement("tr");
        const check = document.createElement("input");
        check.type = "checkbox";
        const source = item.device ? item.device + " · " + item.Source : item.Source;
        check.setAttribute("aria-label", "选择 " + source + " 到 " + (item.Host || item.Dest));
        check.onchange = () => {
            if (check.checked) selected.add(item);
            else selected.delete(item);
            selectionChanged();
        };
        tr.onclick = event => {
            if (!busy && event.target !== check && !window.getSelection().toString()) check.click();
        };
        tr.insertCell().append(check);
        const dest = item.Host && item.Dest.startsWith(":") ? item.Host + item.Dest : item.Host || item.Dest;
        for (const value of [source, item.Network.toUpperCase(), dest, item.Chain, item.Rule, bytes(item.Up), bytes(item.Down)]) {
            const cell = tr.insertCell();
            cell.textContent = value || "—";
            cell.title = cell.textContent;
        }
        if (item.Host && item.Dest && !item.Dest.startsWith(":")) {
            tr.cells[3].title += " · " + item.Dest;
        }
        if (item.Issue) {
            const issue = document.createElement("small");
            issue.className = "mcIssue";
            issue.textContent = item.Issue;
            tr.cells[4].prepend(issue);
            tr.cells[4].title = item.Issue + " · " + tr.cells[4].title;
        }
        return tr;
    }

    function render() {
        const query = el("mcFilter").value.trim().toLowerCase();
        const issues = el("mcOnlyIssues").checked;
        visibleRows = snapshot.filter(r => (!issues || r.Issue) &&
            [r.device, r.Source, r.Host, r.Dest, r.Rule, r.Chain, r.Network, r.Issue].join(" ").toLowerCase().includes(query));
        const list = el("mcConnections").closest(".mcList");
        const top = list.scrollTop;
        el("mcConnections").replaceChildren(...visibleRows.map(row));
        list.scrollTop = top;
        el("mcRange").textContent = "显示 " + visibleRows.length + " / " + snapshot.length + " 条";
        notice(!visibleRows.length ? "暂无匹配的活动连接" : issues ? "疑似无响应指 TCP 已上传，连接满 30 秒仍无下载" :
            paused ? "已暂停刷新" : "勾选后暂停刷新，悬停可查看完整内容");
        controls();
    }

    async function refresh() {
        clearTimeout(timer);
        timer = null;
        const token = ++generation;
        selected.clear();
        el("mcRoutePicker").hidden = true;
        controls();
        try {
            const result = await request("snapshot", {Gzip: typeof DecompressionStream === "function"});
            if (token !== generation || !opened()) return;
            snapshot = result.items || [];
            const names = clientNames();
            for (const item of snapshot) {
                const ip = item.Source.startsWith("[") ? item.Source.slice(1).split("]")[0] :
                    item.Source.replace(/^(\d+(?:\.\d+){3}):\d+$/, "$1");
                item.device = names.get(ip.toLowerCase());
            }
            active = result.active;
            el("mcOverride").hidden = !active;
            el("mcRouteInfo").textContent = active ? "临时出口　" + active.Host + " → " + active.Group : "";
            el("mcTotals").replaceChildren(...[
                ["连接", result.total], ["累计上传", bytes(result.up || 0)], ["累计下载", bytes(result.down || 0)]
            ].map(([label, value]) => {
                const span = document.createElement("span");
                const count = document.createElement("b");
                count.textContent = value;
                span.append(label, count);
                return span;
            }));
            render();
            scheduleRefresh();
        } catch (e) {
            if (token !== generation) return;
            paused = true;
            snapshot = visibleRows = [];
            el("mcConnections").replaceChildren();
            el("mcTotals").textContent = el("mcRange").textContent = "";
            el("mcOverride").hidden = true;
            notice(e.message + "，点击「继续刷新」重试", true);
            controls();
        }
    }

    function open() {
        stop();
        if (typeof clientList !== "undefined" && !clientList?.length && typeof genClientList === "function") {
            try { genClientList(); } catch (_) { /* 部分固件未提供客户端列表 */ }
        }
        const interval = el("mcInterval");
        try {
            const value = localStorage.getItem(intervalKey);
            if (Array.from(interval.options).some(option => option.value === value)) interval.value = value;
        } catch (_) { /* 保留当前选择 */ }
        paused = busy = false;
        el("mcTotals").textContent = el("mcRange").textContent = "";
        el("mcTraffic").showModal();
        const list = el("mcConnections").closest(".mcList");
        if (!list.querySelector("colgroup")) {
            mcResizeColumns(list, "traffic", ["34px", "17%", "6%", "", "21%", "16%", "9%", "9%"],
                [0, 90, 46, 90, 76, 76, 68, 68]);
        }
        notice("正在读取活动连接…");
        refresh();
    }
    function pause(force = false) {
        if (paused && !force) {
            paused = false;
            search();
            refresh();
            return;
        }
        generation++;
        clearTimeout(timer);
        paused = true;
        notice("已暂停刷新");
        controls();
    }
    function search() {
        selected.clear();
        el("mcRoutePicker").hidden = true;
        el("mcConnections").closest(".mcList").scrollTop = 0;
        render();
    }

    async function choose() {
        const token = generation;
        busy = true;
        controls();
        try {
            const groups = [];
            do {
                const result = await request("groups", {Offset: groups.length});
                if (token !== generation) return;
                groups.push(...result.items);
                if (groups.length >= result.count || !result.items.length) break;
            } while (true);
            el("mcRouteGroup").replaceChildren(...groups.map(name => new Option(name, name)));
            el("mcRoutePicker").hidden = false;
            el("mcRouteGroup").focus();
            notice("仅匹配 " + single().Host + "，影响所有设备的新连接，重载或重启后失效");
        } catch (e) { if (token === generation) notice(e.message, true); }
        finally { if (token === generation) { busy = false; controls(); } }
    }

    function confirmChange(action, args, title, message) {
        clearTimeout(timer);
        generation++;
        paused = true;
        controls();
        mcConfirm(message, async () => {
            const token = generation;
            busy = true;
            controls();
            notice("正在处理…");
            try {
                await request(action, args);
                if (token !== generation) return;
                busy = false;
                await refresh();
            } catch (e) {
                if (token !== generation) return;
                busy = false;
                notice(e.message, true);
                controls();
            }
        }, null, title, "确认");
    }
    function disconnect() {
        const ids = Array.from(selected, item => item.ID);
        if (!ids.length || busy) return;
        const token = generation;
        const target = single() ? single().Source + " → " + (single().Host || single().Dest) :
            "将断开已勾选的 " + ids.length + " 条连接，其他连接不受影响";
        mcConfirm(target + "\n正在进行的传输可能中断，应用可自动重连", async () => {
            if (token !== generation || !opened()) return;
            busy = true;
            controls();
            let closed = 0, failed = 0;
            try {
                // 每批不超过软件中心的请求上限，只发送确认时已选的连接编号
                for (let i = 0; i < ids.length; i += 12) {
                    notice("正在断开 " + i + " / " + ids.length);
                    const result = await request("close_selected", {IDs: ids.slice(i, i + 12)});
                    if (token !== generation) return;
                    closed += result.closed;
                    failed += result.failed;
                }
            } catch (_) {
                if (token !== generation) return;
                failed = ids.length - closed;
            }
            busy = false;
            const message = "断开请求成功 " + closed + " 条" + (failed ? "，未确认 " + failed + " 条" : "");
            await refresh();
            if (opened() && generation === token + 1) {
                if (el("mcTrafficNotice").classList.contains("mcError")) {
                    notice(message + "，列表刷新失败，请点击「继续刷新」", true);
                } else {
                    notice(message + "，刷新已暂停", failed > 0);
                }
            }
        }, null, "断开所选连接？", "确认断开");
    }
    function apply() {
        const group = el("mcRouteGroup").value;
        confirmChange("route", {ID: single().ID, Host: single().Host, Group: group}, "临时更改出口？",
            single().Host + " → " + group + "\n所有设备到此域名的新连接都会受影响，核心将热重载，连接可能短暂波动\n可恢复原规则，不写入 YAML");
    }
    function restore() {
        confirmChange("restore", active, "恢复原规则？", "将热重载运行副本，取消 " + active.Host + " 的临时出口，连接可能短暂波动");
    }
    function report(raw = el("proc_status").hidden) {
        el("proc_status").hidden = !raw;
        el("mcChecks").hidden = raw;
        el("mcResources").hidden = raw || !el("mcResources").textContent;
        el("mcRaw").value = raw ? "返回概览" : "完整报告";
    }

    function summary(text) {
        const checks = [];
        const resources = [];
        let errors = 0;
        for (const line of text.split(/\r?\n/)) {
            if (/^网络诊断\s/.test(line)) break;
            if (/^(可用内存|系统负载|连接跟踪表)/.test(line)) resources.push(line);
            const match = line.match(/^\[(通过|异常|提示|停用)\] (.+)/);
            if (!match) continue;
            const [, state, description] = match;
            const entry = document.createElement("div");
            const icon = document.createElement("b");
            icon.textContent = state === "通过" ? "✓" : state;
            icon.setAttribute("aria-label", state);
            if (state === "异常") {
                entry.className = "mcAlert";
                errors++;
            } else if (state !== "通过") entry.className = "mcHint";
            entry.append(icon, description.replace(/\b(tcp|udp)\b/g, value => value.toUpperCase()));
            checks.push(entry);
        }
        el("mcCheckBar").hidden = !checks.length;
        const passed = checks.filter(item => !item.className).length;
        el("mcCheckCount").textContent = errors ? errors + " 项异常，建议优先检查" :
            passed ? passed + " 项检查通过" : "检查概览";
        el("mcResources").textContent = resources.join("　 · 　");
        el("mcChecks").replaceChildren(...checks.sort((a, b) =>
            Number(b.classList.contains("mcAlert")) - Number(a.classList.contains("mcAlert"))));
        report(!checks.length);
    }

    function showProbes(rows, phase) {
        const list = el("mcProbeRows");
        list.hidden = false;
        list.replaceChildren(...rows.map(row => {
            const item = document.createElement("div");
            const name = document.createElement("strong");
            name.textContent = row.kind;
            const destination = document.createElement("div");
            destination.textContent = row.host || "—";
            const detail = document.createElement("small");
            detail.textContent = row.skip || row.path ||
                (phase === "done" ? "未捕获出口信息" : "按当前规则选择出口");
            destination.append(detail);
            const result = document.createElement("span");
            if (row.skip) {
                result.textContent = "已跳过";
            } else if (row.failure) {
                result.className = "mcProbeFailure";
                result.textContent = row.failure;
            } else if (row.delay > 0) {
                result.className = "mcProbeSuccess";
                result.textContent = row.delay + " ms";
            } else {
                result.textContent = phase === "running" ? "测试中…" : "待测试";
            }
            item.append(name, destination, result);
            return item;
        }));
    }

    let probeGeneration = 0;
    async function probe() {
        const dialog = el("mcProbe");
        const run = el("mcProbeRun");
        const status = el("mcProbeStatus");
        const current = ++probeGeneration;
        const visible = () => dialog.open && current === probeGeneration;
        el("mcProbeRows").hidden = true;
        run.disabled = true;
        run.onclick = null;
        run.value = "开始测试";
        status.textContent = "正在读取当前出口和测速地址…";
        dialog.showModal();
        try {
            const plan = await request("probe_plan");
            if (!visible()) return;
            showProbes(plan.rows, "preview");
            if (plan.rows.every(row => row.skip)) {
                status.textContent = "没有可测试的路径，请检查策略组的 url 和代理提供商的 health-check.url";
                return;
            }
            status.textContent = "确认后访问以上站点，不切换节点或修改配置";
            run.disabled = false;
            run.onclick = async () => {
                run.disabled = true;
                run.value = "测试中…";
                showProbes(plan.rows, "running");
                status.textContent = "正在测试，请稍候…";
                try {
                    const data = await request("probe", {ID: plan.id});
                    if (!visible()) return;
                    showProbes(data.rows, "done");
                    const tested = data.rows.filter(row => !row.skip);
                    const passed = tested.filter(row => row.delay > 0).length;
                    status.textContent = tested.length + " 项已测试，" + passed + " 项通过，结果仅代表所列站点";
                    run.value = "重新测试";
                    run.disabled = false;
                } catch (e) {
                    if (!visible()) return;
                    showProbes(plan.rows, "preview");
                    status.textContent = e.message;
                    run.value = "开始测试";
                    run.disabled = false;
                }
            };
        } catch (e) {
            if (visible()) status.textContent = e.message;
        }
    }
    document.addEventListener("visibilitychange", () => {
        if (!opened() || paused || busy) return;
        if (document.hidden) { clearTimeout(timer); generation++; }
        else refresh();
    });
    return {summary, report, open, stop, search, selectAll, pause, intervalChanged, disconnect, choose, apply, restore, probe};
})();
