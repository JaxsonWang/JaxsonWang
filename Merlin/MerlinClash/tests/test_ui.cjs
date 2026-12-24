const assert = require("node:assert/strict");
const {readFileSync} = require("node:fs");
const {join} = require("node:path");
const {test} = require("node:test");
const vm = require("node:vm");

const root = join(__dirname, "..", "merlinclash");
const page = readFileSync(join(root, "webs/Module_merlinclash.asp"), "utf8");
const scripts = [...page.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(match => match[1]);

test("插件资源使用固件的静态文件路径，新增操作沿用原版链接按钮", () => {
    for (const file of ["merlinclash.css", "merlinclash-editor.js", "mc-menu.js"]) {
        const attr = file.endsWith(".css") ? "href" : "src";
        assert.ok(page.includes(attr + '="/res/' + file + '"'), file);
        assert.ok(readFileSync(join(root, "res", file)).length);
    }
    assert.doesNotMatch(page, /<button\b[^>]*class="ks_btn"/);
    for (const script of scripts) new vm.Script(script);
});

test("首页及自定规则接口都能读取夹有制表符的 Base64 字段", () => {
    const requests = [];
    const context = {$: {ajax: options => requests.push(options)}};
    vm.runInNewContext(scripts[0], context);
    context.intoQueue = context.$.ajax;
    context.get_dbus_data();
    context.refresh_acl_table();
    context.getaclconfigsmax();
    assert.equal(requests.length, 3);

    const settings = {merlinclash_version: "1.4.2", note: "a\tb"};
    for (let i = 1; i <= 3; i++) {
        settings["merlinclash_acl_type_" + i] = "RE9NQUlO";
        settings["merlinclash_acl_content_" + i] = "ZXhhbXBsZQ";
    }
    const valid = JSON.stringify({result: [settings]});
    const broken = valid.replace(/RE9N|ZXhh/g, value => value + "\t");
    assert.throws(() => JSON.parse(broken), SyntaxError);
    for (const request of requests) {
        assert.equal(request.dataType, "json");
        assert.equal(request.dataFilter(valid), valid);
        assert.deepEqual(JSON.parse(request.dataFilter(broken)).result[0], settings);
    }
});

test("保留固件导航，移除远程公告及占位", () => {
    assert.match(page, /id="TopBanner"/);
    assert.doesNotMatch(page, /push_message|notice_show|showmsg\d/);
});

test("当前配置分片读取缺失时不展示残缺数据，重试后还原跨片中文", async () => {
    const source = readFileSync(join(root, "res/merlinclash-editor.js"), "utf8");
    const bytes = Buffer.from("#".repeat(1343) + "中文\r\n" + "规则".repeat(2500));
    const view = {value: ""};
    const status = {classList: {add() {}, remove() {}}};
    const elements = {yaml_content1: view, mcRuntimeStatus: status, mcRuntimeRetry: {}};
    let truncated = true;
    const context = {
        atob, TextDecoder,
        document: {getElementById: key => elements[key]},
        db_merlinclash_tmp: {merlinclash_set_yamlsel_start: "demo"},
        intoQueue(request) {
            const {params: [action, name, kind, index]} = JSON.parse(request.data);
            assert.equal(name, "demo");
            assert.equal(kind, "runtime");
            if (action === "info") {
                request.success({result: "info|rev|" + bytes.length + "|local|"});
                return;
            }
            assert.equal(action, "read");
            const length = truncated && index === 1 ? 100 : 1344;
            const part = bytes.subarray(index * 1344, index * 1344 + length);
            request.success({result: "data|" + part.toString("base64")});
        }
    };
    const editor = vm.runInNewContext(source + "\nMCEditor", context);
    await editor.runtime();
    assert.equal(view.hidden, true);
    assert.equal(view.value, "");
    assert.equal(elements.mcRuntimeRetry.hidden, false);
    assert.match(status.textContent, /第 2 段/);
    truncated = false;
    await editor.runtime();
    assert.equal(view.hidden, false);
    assert.equal(view.value, bytes.toString());
    assert.equal(elements.mcRuntimeRetry.hidden, true);
});

test("保存并应用不会切换配置，切换仍需重启并保存", () => {
    const select = {value: "other"};
    const notes = [];
    const control = {
        is: () => false,
        text(value) { notes.push(value); return this; },
        toggleClass() { return this; },
        addClass() { return this; }
    };
    const context = {
        E: id => id === "merlinclash_enable" ? {checked: true} : select,
        $: () => control,
        MCEditor: {describe() {}}
    };
    vm.runInNewContext(scripts[0], context);
    context.db_merlinclash.merlinclash_set_yamlsel_start = "demo";
    context.db_merlinclash_tmp.merlinclash_set_yamlsel_start = "demo";
    context.mcMessage = text => notes.push(text);
    context.intoQueue = () => assert.fail("不应提交切换请求");
    context.yaml_sel_change(select);
    assert.equal(context.db_merlinclash.merlinclash_set_yamlsel_start, "demo");
    assert.equal(context.apply(true), false);
    assert.equal(notes.length, 2);
    for (const text of notes) assert.match(text, /重启&保存/);
    select.value = "demo";
    context.yaml_sel_change(select);
    assert.equal(notes.at(-1), "");
});

test("附加功能只保留大陆白名单和本地内核更新，旧 Geo 设置不再参与页面初始化", () => {
    assert.doesNotMatch(page, /geoip_update|clash_update_ipdb|merlinclash_(?:set_geo|db_geo)|Geo数据库/i);
    const menu = readFileSync(join(root, "res/mc-menu.js"), "utf8");
    new vm.Script(menu);
    assert.doesNotMatch(menu, /GeoIP 在线更新|Geo 数据库说明/);
    const context = {E: () => ({}), $: () => ({attr() {}})};
    vm.runInNewContext(scripts[0], context);
    context.mcConfirm = (_, accept) => accept();
    let sent;
    context.push_data = (method, action, fields) => { sent = {method, action, fields}; };
    context.chnroute_update(25);
    assert.equal(sent.method, "clash_update_chnroute.sh");
    assert.equal(sent.action, 25);
    assert.deepEqual(Object.keys(sent.fields).sort(), ["merlinclash_action", "merlinclash_db_chnroute_updatetime"]);
});

test("网关区分生成令牌失败、绑定地址错误和端口冲突，失败时清空上次令牌", async () => {
    const source = readFileSync(join(root, "res/merlinclash-editor.js"), "utf8");
    const fields = {mcGatewayApply: {getAttribute() {}, setAttribute() {}, removeAttribute() {}},
        mcGatewayMode: {}, mcGatewayState: {}, mcGatewayKey: {value: "previous"},
        mcGatewayToken: {}, mcTokenToggle: {setAttribute() {}}, mcTokenCopy: {}};
    let response;
    const context = {document: {getElementById: id => fields[id]},
        intoQueue: req => req.success({result: response})};
    const editor = vm.runInNewContext(source + "\nMCEditor", context);
    for (const [code, reason] of [["token", "令牌"], ["port", "9998"], ["address", "IPv4"], ["controller", "控制器"]]) {
        response = code;
        await editor.mcp("read");
        assert.ok(fields.mcGatewayState.textContent.includes(reason));
        assert.equal(fields.mcGatewayToken.hidden, true);
        assert.equal(fields.mcGatewayKey.value, "");
    }
    response = "read|running|192.0.2.1|" + "a".repeat(48);
    await editor.mcp("read");
    assert.equal(fields.mcGatewayToken.hidden, false);
    assert.equal(fields.mcGatewayKey.type, "password");
    editor.toggleToken();
    assert.equal(fields.mcGatewayKey.type, "text");
    editor.toggleToken();
    let copied;
    context.navigator = {clipboard: {writeText(value) { copied = value; }}};
    context.setTimeout = () => {};
    await editor.copyToken();
    assert.equal(copied, "a".repeat(48));
    assert.equal(fields.mcGatewayKey.type, "password");
    assert.equal(fields.mcTokenCopy.textContent, "已复制");
    editor.clearToken();
    assert.equal(fields.mcGatewayKey.value, "");
    assert.equal(fields.mcGatewayToken.hidden, true);
});

test("保存并应用是唯一的手动热重载入口，表单为空也只提交一次", () => {
    assert.doesNotMatch(page, /mcReload|reloadProfile|校验并重载/);
    assert.equal(page.match(/id="mcSmartApply"/g).length, 1);
    assert.match(page, /id="mcSmartApply"[^>]*onclick="apply\(true\)"/);
    const elements = {merlinclash_enable: {}, merlinclash_set_yamlsel_start: {}};
    const requests = [];
    let busy = false;
    const widget = {
        attr() { busy = true; return this; },
        removeAttr() { busy = false; return this; },
        is() { return busy; },
        text() { return this; },
        removeClass() { return this; }
    };
    const context = {E: id => elements[id], $: () => widget};
    vm.runInNewContext(scripts[0], context);
    context.intoQueue = request => requests.push(request);
    context.saveAndApply({});
    assert.equal(context.apply(true), false);
    assert.equal(requests.length, 1);
    const body = JSON.parse(requests[0].data);
    assert.equal(body.method, "clash_config.sh");
    assert.deepEqual(body.params, ["smart"]);
    assert.deepEqual(body.fields, {});
    assert.equal(elements.merlinclash_set_yamlsel_start.disabled, true);
    requests[0].complete();
    assert.equal(elements.merlinclash_set_yamlsel_start.disabled, false);
    assert.equal(busy, false);
});

test("原始订阅只提交单个链接、名称、UA 和更新周期，忽略旧模板设置", () => {
    assert.doesNotMatch(page, /merlinclash_sub_type|MCrule|APrule|subLinkGeneratorModal|subc_rule_change|节点覆写/);
    const form = {rename: "Demo", links: "https://example.org/feed?a=1&b=2", useragent: "test", updatecycle: "86400"};
    const context = {E: id => ({value: form[id.replace("merlinclash_sub_", "")]}), Base64: {encode: btoa}};
    vm.runInNewContext(scripts[0], context);
    let request;
    context.db_merlinclash.merlinclash_sub_type = "MCrule";
    context.push_data = (script, action, fields) => { request = {script, action, fields}; };
    context.get_online_yaml3("subscribe");
    assert.equal(request.script, "clash_subscribe.sh");
    assert.equal(request.action, "subscribe");
    assert.deepEqual(Object.keys(request.fields).sort(), ["merlinclash_action", "merlinclash_sub_links",
        "merlinclash_sub_rename", "merlinclash_sub_updatecycle", "merlinclash_sub_useragent"]);
    assert.equal(atob(request.fields.merlinclash_sub_links), form.links);
    form.links += "|https://second.example/feed";
    context.mcMessage = text => assert.match(text, /分开添加/);
    assert.equal(context.get_online_yaml3("subscribe"), false);
});

test("在线订阅初始收起，展开和收起不清除链接或提交设置", () => {
    assert.match(page, /id="mcToggleSubscription"[^>]*aria-controls="subscribe" aria-expanded="false"/);
    assert.match(page, /<tr id="subscribe" hidden>/);
    const row = {hidden: true};
    const toggle = {setAttribute(name, value) { this[name] = value; }};
    const context = {E(id) { assert.equal(id, "subscribe"); return row; }};
    vm.runInNewContext(scripts[0], context);
    context.toggleSubscription(toggle);
    assert.equal(row.hidden, false);
    assert.equal(toggle["aria-expanded"], "true");
    assert.equal(toggle.textContent, "收起订阅");
    context.toggleSubscription(toggle);
    assert.equal(row.hidden, true);
    assert.equal(toggle["aria-expanded"], "false");
    assert.equal(toggle.textContent, "在线订阅");
});

test("标题栏关闭复用各自的关闭操作，确认框点叉不会提交", () => {
    const dialogs = [...page.matchAll(/<dialog\b([^>]*)>([\s\S]*?)<\/dialog>/g)];
    for (const [, attributes, body] of dialogs) {
        if (attributes.includes("mcMessage")) continue;
        assert.match(body, /<h2\b/);
        assert.equal(body.match(/\bdata-mc-close\b/g)?.length, 1, attributes);
    }
    const title = {before() {}};
    const dismiss = {};
    const dialog = {
        querySelector: selector => selector === "h2" ? title : {},
        querySelectorAll: () => [{focus() {}}, {focus() {}}],
        showModal() {},
        close() { this.onclose(); },
        remove() {}
    };
    const context = {
        E: id => ({content: {firstElementChild: {cloneNode: () => id === "mcDismissTemplate" ? dismiss : dialog}}}),
        document: {createElement: () => ({append() {}}), body: {appendChild() {}}}
    };
    vm.runInNewContext(scripts[0], context);
    let cancelled = false;
    context.mcConfirm("断开连接？", () => assert.fail("意外确认"), () => { cancelled = true; });
    dismiss.onclick();
    assert.ok(cancelled);
});

test("完整启动成功后倒计时一秒，失败保留日志，其他任务仍使用原倒计时", () => {
    function run(text) {
        const controls = {mcLogResume: {hidden: true}, ok_button: {style:{}}, ok_button1: {}, log_content3: {}};
        const timers = [];
        const ctx = {E: id => controls[id], setTimeout: (_, ms) => timers.push(ms)};
        vm.runInNewContext(scripts[0], ctx);
        ctx.intoQueue = request => request.success(text + "\nBBABBBBC");
        ctx.get_realtime_log();
        return [controls.ok_button1.value, timers.length];
    }
    assert.deepEqual(run("[启动耗时] 网络就绪 1200 ms\n开启MerlinClash成功"), ["自动关闭（1）", 1]);
    assert.deepEqual(run("[启动耗时] 预检失败"), ["关闭", 0]);
    assert.deepEqual(run("订阅完成"), ["自动关闭（5）", 1]);
});

test("状态请求在隐藏时暂停，重复唤醒不叠加请求或定时器", () => {
    const requests = [], timers = new Set();
    const context = {
        document: {hidden: false},
        setTimeout(callback) { timers.add(callback); return callback; },
        clearTimeout(callback) { timers.delete(callback); }
    };
    vm.runInNewContext(scripts[0], context);
    context.db_merlinclash.merlinclash_enable = "1";
    context.intoQueue = request => requests.push(request);
    context.get_clash_status_front();
    context.get_clash_status_front();
    assert.equal(requests.length, 1);
    context.document.hidden = true;
    requests[0].complete();
    context.get_clash_status_front();
    assert.equal(timers.size, 0);
    assert.equal(requests.length, 1);
    context.document.hidden = false;
    context.get_clash_status_front();
    requests[1].complete();
    assert.equal(timers.size, 1);
});

test("下载只使用本次响应的导出文件，保留原下载名称", () => {
    const downloads = [];
    const context = {document: {createElement: () => ({click() { downloads.push([this.href, this.download]); }})}};
    vm.runInNewContext(scripts[0], context);
    let errors = 0;
    context.mcMessage = () => errors++;
    const name = "mc_backup.tar.gz";
    const file = "mc-" + "1".repeat(32) + "-" + name;
    context.downloadExport({result: file}, name);
    context.downloadExport({result: "failed"}, name);
    context.downloadExport({result: file}, "clash_run.log");
    assert.deepEqual(downloads, [["/_temp/" + file, name]]);
    assert.equal(errors, 2);
});
