// 使用软件中心已登录的接口读写，不把完整 YAML 放入 DBus
const MCEditor = (() => {
    const el = id => document.getElementById(id);
    let current = null;
    const editor = () => el("mcSourceEditor");
    const chunkSize = 1344;
    function notice(text, error = false) {
        const status = el("mcSourceNotice");
        status.textContent = text;
        status.classList.toggle("mcError", error);
    }

    function rpc(method, ...params) {
        return new Promise((resolve, reject) => intoQueue({
            url: "/_api/", type: "POST", dataType: "json", cache: false,
            data: JSON.stringify({id: Date.now() % 100000000, method, params, fields: ""}),
            success: response => resolve(String(response.result || "")),
            error: (_, reason) => reject(Error(reason === "parsererror" ?
                "路由器返回的数据格式不完整" : "未收到路由器响应，请检查连接"))
        }));
    }

    async function info(name, kind) {
        const result = await rpc("clash_editor.sh", "info", name, kind);
        const [ok, revision, size, mode, changes] = result.split("|");
        if (ok === "missing") throw Error(kind === "runtime" ? "尚未生成运行副本，请先启动该配置" : "配置文件不存在，请重新选择");
        if (ok !== "info" || !revision || !/^\d+$/.test(size) || !Number.isSafeInteger(+size)) {
            throw Error("无法读取配置文件信息");
        }
        return {revision, size: +size, mode, changes, name, kind};
    }

    async function read(name, kind, progress, active = () => true, source, part) {
        const file = source ? {...source} : await info(name, kind);
        const start = part ? part.start : 0;
        const end = part ? part.end : file.size;
        const bytes = new Uint8Array(end - start);
        for (let offset = start - start % chunkSize; offset < end; offset += chunkSize) {
            if (!active()) return;
            const index = offset / chunkSize;
            const result = await rpc("clash_editor.sh", "read", name, kind, index);
            const length = Math.min(chunkSize, file.size - offset);
            const encoded = result.slice(5);
            if (!result.startsWith("data|") || encoded.length !== Math.ceil(length / 3) * 4 ||
                !/^[A-Za-z0-9+/]+={0,2}$/.test(encoded)) {
                throw Error("第 " + (index + 1) + " 段数据不完整，已停止读取");
            }
            const chunk = atob(encoded);
            if (chunk.length !== length) throw Error("文件长度与路由器记录不一致");
            const limit = Math.min(offset + length, end);
            for (let i = Math.max(start, offset); i < limit; i++) bytes[i - start] = chunk.charCodeAt(i - offset);
            if (progress && active()) progress("正在读取 " + Math.floor((limit - start) * 100 / bytes.length) + "%");
        }
        if (!active()) return;
        const latest = await info(name, kind);
        if (file.revision !== latest.revision || file.size !== latest.size) {
            throw Error("读取期间配置已更新，请重新读取");
        }
        file.bytes = bytes;
        return file;
    }

    const selected = () => el("merlinclash_set_yamlsel_edit").value;
    async function open(kind, section = "", name = selected()) {
        if (!name) return mcMessage("请先选择配置文件");
        const modal = el("mcSourceDialog");
        const picker = el("mcSection");
        el("mcSectionBar").hidden = true;
        saveLabel(section);
        const retry = el("mcSourceRetry");
        const save = el("mcSourceSave");
        const request = {};
        modal.request = request;
        modal.classList.add("mcCompact");
        const active = () => modal.open && modal.request === request;
        current = null;
        el("mcSourceTitle").textContent = (kind === "nodes" ? "独立节点 · " : "编辑源文件 · ") + name;
        el("mcRulesOption").hidden = el("mcNodeHint").hidden = true;
        editor().value = "";
        editor().hidden = save.hidden = retry.hidden = true;
        retry.onclick = () => open(kind, section, name);
        notice("正在读取…");
        if (!modal.open) modal.showModal();
        try {
            let source, part;
            if (kind === "source") {
                source = await info(name, kind);
                const index = await rpc("clash_editor.sh", "sections", name, kind);
                if (!active()) return;
                const parts = new Map();
                picker.replaceChildren(new Option("完整 YAML", ""));
                for (const item of index.split("|").slice(1)) {
                    const [key, start, end] = item.split(":");
                    if (!/^[a-z-]+$/.test(key) || !(+start >= 0 && +start < +end && +end <= source.size)) continue;
                    parts.set(key, {start: +start, end: +end});
                    picker.add(new Option(key, key));
                }
                el("mcSectionBar").hidden = !parts.size;
                picker.value = section;
                part = parts.get(section);
                picker.onchange = () => {
                    const next = picker.value;
                    const change = () => open(kind, next, name);
                    if (dirty()) {
                        picker.value = section;
                        mcConfirm("切换后会丢失当前未保存的修改", change, null, "切换分区？", "放弃并切换");
                    } else change();
                };
                if (section && !part) throw Error("该分区已变化，请重新打开源文件");
                modal.classList.remove("mcCompact");
            }
            const file = await read(name, kind, notice, active, source, part);
            if (file) file.section = section;
            if (!active()) return;
            const text = new TextDecoder("utf-8", {fatal: true, ignoreBOM: true}).decode(file.bytes);
            file.crlf = text.includes("\r\n");
            editor().placeholder = kind === "nodes" ? "proxies:\n  - name: office\n    type: socks5\n    server: 192.0.2.10\n    port: 1080\ngroups: [手动选择]" : "";
            editor().value = text;
            file.before = editor().value;
            current = file;
            el("mcNodeHint").hidden = kind !== "nodes";
            el("mcRulesOption").hidden = kind !== "source" || !["local", "rules"].includes(file.mode);
            el("mcUseRules").checked = file.mode === "rules";
            modal.classList.remove("mcCompact");
            editor().hidden = save.hidden = false;
            notice(kind === "nodes" ? "仅修改独立节点文件，清空后保存将移除全部附加节点" :
                file.mode === "original" ? "保留订阅原文，手动编辑的内容会在下次更新时被覆盖" :
                file.mode === "managed" ? "此文件由模板管理，后续订阅更新可能覆盖修改" :
                "保留本地原文，上次生成运行副本时调整的字段：" + (file.changes || "无"));
            editor().setSelectionRange(0, 0);
            editor().focus();
            editor().scrollTop = 0;
        } catch (e) {
            if (!active()) return;
            notice(e instanceof TypeError ? "无法按 UTF-8 解码，请检查文件编码" : e.message, true);
            retry.hidden = false;
            retry.focus();
        }
    }

    function saveLabel(section) {
        el("mcSourceSave").value = section ? "校验并保存分区" : "校验并保存";
    }

    function dirty() {
        return current && (editor().value !== current.before || el("mcUseRules").checked !== (current.mode === "rules"));
    }

    function close() {
        if (el("mcSourceClose").disabled) return;
        function discard() {
            el("mcSourceDialog").close();
            editor().value = "";
            current = null;
        }
        if (dirty()) {
            mcConfirm("关闭后将丢失未保存的修改", discard, null, "放弃修改？", "放弃修改");
        } else {
            discard();
        }
    }

    async function save() {
        if (!current) return;
        const file = current;
        const mode = el("mcUseRules").checked ? "rules" : "local";
        const unchanged = editor().value === file.before;
        const bytes = unchanged ? file.bytes : new TextEncoder().encode(file.crlf ? editor().value.replace(/\n/g, "\r\n") : editor().value);
        if (bytes.length > 4194304) return notice("文件超过 4 MB，未提交", true);
        if (!bytes.length && file.kind === "source") return notice("源文件不能为空", true);
        const id = Date.now().toString(16) + Math.random().toString(16).slice(2);
        const filename = "mcedit-" + id + ".txt";
        const data = new FormData();
        data.append(filename, new Blob([bytes], {type:"text/plain"}), filename);
        const buttons = [el("mcSourceSave"), el("mcSourceClose"), el("mcSourceDialog").querySelector(".mcDismiss"),
            editor(), el("mcUseRules"), el("mcSection")];
        buttons.forEach(b => b.disabled = true);
        notice("正在校验配置…");
        try {
            await new Promise((resolve, reject) => intoQueue({
                url: "/_upload", type: "POST", data, cache: false, processData: false, contentType: false,
                success: resolve, error: () => reject(Error("上传失败，编辑内容已保留"))
            }));
            const result = await rpc("clash_editor.sh", file.section ? "section" : "save",
                file.name, file.kind, id, file.revision, mode, file.section || "");
            if (result === "invalid_section") return notice("请保留当前顶层键，检查缩进、锚点和合并后的文件大小", true);
            if (!reportConfig({result})) return notice(el("mcApplyResult").textContent, true);
            current = null;
            el("mcSourceDialog").close();
            editor().value = "";
            mcMessage(el("mcApplyResult").textContent, null, "保存结果");
        } catch (e) { notice(e.message, true); }
        finally { buttons.forEach(b => b.disabled = false); }
    }

    async function download(kind) {
        const name = selected();
        if (!name) return mcMessage("请先选择配置文件");
        try {
            const file = await read(name, kind);
            const link = document.createElement("a");
            link.href = URL.createObjectURL(new Blob([file.bytes]));
            link.download = name + (kind === "runtime" ? "-runtime" : "") + ".yaml";
            link.click();
            setTimeout(() => URL.revokeObjectURL(link.href), 1000);
        } catch (e) {
            mcConfirm(e.message, () => download(kind), null, "下载失败", "重新下载");
        }
    }

    async function runtime() {
        const field = el("yaml_content1");
        const status = el("mcRuntimeStatus");
        const retry = el("mcRuntimeRetry");
        if (field.busy) return;
        field.busy = true;
        field.hidden = retry.hidden = true;
        field.value = "";
        status.hidden = false;
        status.classList.remove("mcError");
        const progress = text => { status.textContent = text; };
        progress("正在读取运行副本…");
        try {
            const name = db_merlinclash_tmp.merlinclash_set_yamlsel_start;
            if (!name) throw Error("请先选择并启动配置");
            const file = await read(name, "runtime", progress);
            field.value = new TextDecoder().decode(file.bytes);
            status.hidden = true;
            field.hidden = false;
            field.scrollTop = field.scrollLeft = 0;
        } catch (e) {
            progress(e.message);
            status.classList.add("mcError");
            retry.hidden = false;
        } finally {
            field.busy = false;
        }
    }

    let tokenGeneration = 0;
    function setTokenVisible(visible) {
        el("mcGatewayKey").type = visible ? "text" : "password";
        const toggle = el("mcTokenToggle");
        toggle.textContent = visible ? "隐藏" : "显示";
        toggle.setAttribute("aria-pressed", String(visible));
    }

    function clearToken() {
        tokenGeneration++;
        el("mcGatewayToken").hidden = true;
        el("mcGatewayKey").value = "";
        setTokenVisible(false);
        el("mcTokenCopy").textContent = "复制";
    }

    function toggleToken() {
        setTokenVisible(el("mcGatewayKey").type === "password");
    }

    // 固件管理页常用 HTTP，复制时只短暂选择不可见的临时文本
    function copyLegacy(value) {
        const field = document.createElement("textarea");
        field.value = value;
        field.readOnly = true;
        field.style.cssText = "position:fixed;top:0;left:0;opacity:0;pointer-events:none;";
        document.body.appendChild(field);
        try {
            field.select();
            return document.execCommand("copy");
        } finally {
            field.remove();
            el("mcTokenCopy").focus();
        }
    }

    async function copyToken() {
        const token = el("mcGatewayKey").value;
        if (!token) return;
        const generation = tokenGeneration;
        try {
            if (navigator.clipboard && navigator.clipboard.writeText) {
                await navigator.clipboard.writeText(token);
            } else if (!copyLegacy(token)) {
                throw Error("copy");
            }
            if (generation !== tokenGeneration) return;
            el("mcTokenCopy").textContent = "已复制";
            setTimeout(() => {
                if (generation === tokenGeneration) el("mcTokenCopy").textContent = "复制";
            }, 1800);
        } catch (_) {
            if (generation === tokenGeneration) mcMessage("浏览器不允许复制，请点击「显示」后手动复制令牌");
        }
    }

    async function mcp(action) {
        const apply = el("mcGatewayApply");
        if (apply.getAttribute("aria-disabled") === "true") return;
        const status = el("mcGatewayState");
        const control = el("mcGatewayMode");
        clearToken();
        const generation = tokenGeneration;
        apply.setAttribute("aria-disabled", "true");
        try {
            const [mode, state, host, token] = (await rpc("clash_mcp.sh", action)).split("|");
            if (!["off","read","control"].includes(mode)) {
                const messages = {
                    inactive: "请先启动核心并确认运行配置",
                    busy: "正在应用其他设置，请稍后重试",
                    address: "局域网地址不可用，请检查路由器的私网 IPv4 地址",
                    port: "9998 端口已被占用，请检查其他服务",
                    controller: "运行配置的控制器地址不匹配或与网关端口冲突",
                    config: "无法读取运行配置，请查看详细状态",
                    token: "令牌生成或读取失败，请检查辅助程序和存储空间",
                    save: "网关设置保存失败，请检查存储空间",
                    restore: "网关启动失败，旧网关也未能恢复，请查看网关日志"
                };
                status.textContent = messages[mode] || "网关操作失败，请查看 /tmp/merlinclash-mcp.log";
                return;
            }
            control.value = mode;
            status.textContent = mode === "off" ? "已关闭" : state === "running" ? "http://" + host + ":9998/mcp" : "未运行";
            if (token && generation === tokenGeneration) {
                el("mcGatewayKey").value = token;
                el("mcGatewayToken").hidden = false;
            }
        } catch (e) { status.textContent = e.message; }
        finally { apply.removeAttribute("aria-disabled"); }
    }
    async function describe(name) {
        const label = el("mcProfileMode");
        label.textContent = "";
        if (!name) return;
        try {
            const file = await info(name, "source");
            if (el("merlinclash_set_yamlsel_start").value !== name) return;
            label.textContent = file.mode === "original" ? "在线订阅 · 使用原始规则" :
                file.mode === "managed" ? "模板管理 · 沿用已有配置" :
                "本地 YAML · " + (file.mode === "rules" ? "已叠加自定义规则" : "使用文件内规则");
        } catch (e) { label.textContent = e.message; }
    }
    async function checkRelease() {
        const button = el("mcReleaseCheck");
        const label = el("mcReleaseStatus");
        if (button.getAttribute("aria-disabled") === "true") return;
        button.setAttribute("aria-disabled", "true");
        label.textContent = "正在检查正式版…";
        try {
            const response = await rpc("clash_maintenance.sh", "release");
            const match = /^version\|(\d+\.\d+\.\d+)\|(\d+\.\d+\.\d+)$/.exec(response);
            if (!match) throw Error(response === "unknown" ? "无法识别本地内核版本" : "无法获取 GitHub 正式版，请稍后重试");
            const [, local, latest] = match;
            const numbers = latest.split(".").map(Number);
            const delta = local.split(".").map((v, i) => numbers[i] - Number(v)).find(d => d !== 0) || 0;
            label.textContent = "当前 v" + local + (delta > 0 ? " · 可更新至 v" + latest :
                delta === 0 ? " · 已是最新正式版" : " · 官方正式版 v" + latest);
        } catch (e) {
            label.textContent = e.message;
        } finally {
            button.removeAttribute("aria-disabled");
        }
    }

    async function diagnostics() {
        const button = el("mcBundle");
        if (button.disabled) return;
        button.disabled = true;
        let id;
        try {
            button.value = "正在脱敏…";
            const result = await rpc("clash_maintenance.sh", "bundle");
            const match = /^bundle\|([a-f0-9]{32})\|(\d+)$/.exec(result);
            if (!match) throw Error("无法生成诊断包，请先刷新诊断");
            id = match[1];
            const size = +match[2];
            if (!size || size > 4 * 1024 * 1024) throw Error("诊断包大小异常");
            const bytes = new Uint8Array(size);
            for (let offset = 0; offset < size; offset += chunkSize) {
                const data = atob(await rpc("clash_maintenance.sh", "part", id, offset / chunkSize));
                if (data.length !== Math.min(size - offset, chunkSize)) throw Error("诊断包读取不完整，请重试");
                for (let i = 0; i < data.length; i++) bytes[offset + i] = data.charCodeAt(i);
                button.value = "下载 " + Math.floor((offset + data.length) * 100 / size) + "%";
            }
            const link = document.createElement("a");
            link.download = "MerlinClash-diagnostics-" + Date.now() + ".tar.gz";
            link.href = URL.createObjectURL(new Blob([bytes], {type: "application/gzip"}));
            link.click();
            setTimeout(() => URL.revokeObjectURL(link.href), 1000);
        } catch (e) {
            mcMessage(e.message, null, "导出失败");
        } finally {
            if (id) rpc("clash_maintenance.sh", "remove", id).catch(() => {});
            button.value = "脱敏诊断包";
            button.disabled = false;
        }
    }

    return {open, close, save, download, runtime, checkRelease, diagnostics, mcp, clearToken, toggleToken, copyToken, describe};
})();
