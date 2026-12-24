	<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
	<html xmlns="http://www.w3.org/1999/xhtml">
	<html xmlns:v>
	<head>
		<meta http-equiv="X-UA-Compatible" content="IE=Edge"/>
		<meta http-equiv="Content-Type" content="text/html; charset=utf-8" />
		<meta HTTP-EQUIV="Pragma" CONTENT="no-cache">
		<meta HTTP-EQUIV="Expires" CONTENT="-1">
		<link rel="shortcut icon" href="images/favicon.png">
		<link rel="icon" href="images/favicon.png">
		<title>【Magic Catling 2】</title>
		<link rel="stylesheet" type="text/css" href="index_style.css">
		<link rel="stylesheet" type="text/css" href="form_style.css">
		<link rel="stylesheet" type="text/css" href="usp_style.css">
		<link rel="stylesheet" type="text/css" href="css/element.css">
		<link rel="stylesheet" type="text/css" href="/device-map/device-map.css">
		<link rel="stylesheet" type="text/css" href="/js/table/table.css">
		<link rel="stylesheet" type="text/css" href="/res/softcenter.css">
		<link rel="stylesheet" type="text/css" href="/res/merlinclash.css">
		<style type="text/css">
			/* 固件为 ks_btn 指定百分比宽度，链接按钮进入弹性布局时需单独居中文字 */
			#app[skin] .FormTable .ks_btn, #app[skin] .FormTable .ks_btn:hover {
				box-sizing: border-box;
				width: auto;
				height: 27px;
				padding: 0 6px;
				line-height: normal;
				text-align: center;
				text-indent: 0;
				white-space: nowrap;
				vertical-align: middle;
				cursor: pointer;
			}
			#app .FormTable a.ks_btn {
				display: inline-flex;
				align-items: center;
				justify-content: center;
			}
			#app .mcDialog input[type=button], #app .mcDialog input[type=submit],
			#app .FormTable input.button_gen { text-align: center; text-indent: 0; }
			#app[skin] .FormTable .ks_btn.mcPadded { padding: 0 12px; }
			#mcReleaseCheck[aria-disabled="true"], #mcSmartApply[aria-disabled="true"], #mcGatewayApply[aria-disabled="true"] {
				cursor: wait;
				opacity: .6;
			}
			#mcApplyResult:not(:empty) { margin-top: 6px; }
			#mcApplyResult.mc-warning { color: #fc0; }
			#mcProfileMode, #mcGatewayState { margin-left: 6px; vertical-align: middle; white-space: nowrap; }
			#mcProfileActions .SimpleNote { line-height: 30px; }
			#merlinclash_set_yamlsel_start, #merlinclash_set_yamlsel_edit { max-width: 180px; }
			#app .mcDialog {
				box-sizing: border-box;
				width: min(940px, 94vw);
				max-width: 94vw;
				max-height: 92vh;
				margin: auto;
				padding: 0;
				background: #2b373b;
				color: #f5f8f9;
				border: 1px solid #69828a;
				border-radius: 8px;
				box-shadow: 0 12px 40px rgba(0,0,0,.42);
				font: 14px/1.55 Arial, "Microsoft Yahei UI", sans-serif;
				text-align: left;
				color-scheme: dark;
			}
			#app .mcDialog[open] { display: flex; flex-direction: column; }
			#app .mcDialog::backdrop { background: rgba(6,14,17,.68); }
			#app .mcDialog h2 {
				margin: 0;
				padding: 14px 20px;
				font: bold 17px/1.4 Arial, "Microsoft Yahei UI", sans-serif;
				color: #fff;
				background: #394a50;
				border-bottom: 1px solid #526469;
				overflow-wrap: anywhere;
			}
			#app .mcTitleBar { position: relative; flex: none; }
			#app .mcDialog .mcTitleBar h2, #app #mcTraffic .mcTitleBar h2 { padding-right: 56px; }
			#app button.mcDismiss {
				position: absolute;
				top: 50%;
				right: 12px;
				transform: translateY(-50%);
				display: inline-grid;
				place-items: center;
				box-sizing: border-box;
				width: 32px;
				height: 32px;
				padding: 0;
				margin: 0;
				border: 1px solid rgba(220,243,248,.2);
				border-radius: 50%;
				background: #2d4046;
				color: #e1eef1;
				cursor: pointer;
				transition: background-color .15s, border-color .15s, color .15s;
			}
			#app button.mcDismiss svg {
				width: 20px;
				height: 20px;
				fill: none;
				stroke: currentColor;
				stroke-width: 2;
				stroke-linecap: round;
				pointer-events: none;
			}
			#app button.mcDismiss:enabled:hover, #app button.mcDismiss:focus-visible {
				background: #20474c;
				border-color: #7ddbd3;
				color: #a4fff4;
			}
			#app button.mcDismiss:focus-visible { outline: 2px solid #88e5dc; outline-offset: 2px; }
			#app button.mcDismiss:enabled:active { background: #15363a; }
			#app button.mcDismiss:disabled { opacity: .45; cursor: wait; }
			#app #LoadingBar { overflow: auto; }
			#app #loadingBarBlock {
				position: relative;
				table-layout: fixed;
				width: min(770px, calc(100vw - 24px));
				margin: clamp(12px, 30vh - 140px, 58px) auto 12px;
			}
			#app #loadingBarBlock #log_content3 { box-sizing: border-box; }
			#app #mcLogResume { position: fixed; right: 20px; bottom: 20px; z-index: 201; }
			#app #mcLogResume[hidden] { display: none; }
			#app .mcHint .mcBody { font-size: 14px; }
			#app .mcHint .mcBody font { color: #83e6dc; }
			#app .mcBody { padding: 16px 20px; overflow: auto; min-height: 0; }
			#app .mcBody p { margin: 0; line-height: 1.6; color: #d9e5e8; overflow-wrap: anywhere; }
			#app .mcBody a { color: #77e4dc; text-decoration: underline; }
			#app .mcBody > :not([hidden]) ~ :not([hidden]) { margin-top: 10px; }
			#app .mcDialog .mcActionsBar {
				display: flex;
				flex-wrap: wrap;
				flex-shrink: 0;
				align-items: center;
				justify-content: flex-end;
				gap: 8px;
				margin: 0;
				padding: 12px 20px;
				background: #253135;
				border-top: 1px solid #48595f;
			}
			#app .mcDialog .button_gen { margin: 0; font-size: 13px; }
			#app .mcDialog .button_gen:disabled { opacity: .5; cursor: default; }
			#app .mcDialog .button_gen:focus-visible { outline: 2px solid #77d8d1; outline-offset: 2px; }
			#app .mcDialog textarea, #app #yaml_content1 {
				display: block;
				box-sizing: border-box;
				width: 100%;
				height: clamp(150px, 50vh, 520px);
				margin: 0;
				padding: 12px 14px;
				border-radius: 4px;
				border: 1px solid #627a82;
				background: #172327;
				color: #f1f6f7;
				font: 14px/1.6 Menlo, Consolas, monospace;
				text-align: left;
				tab-size: 2;
				resize: none;
				overflow: auto;
			}
			#app .mcDialog textarea:focus, #app #yaml_content1:focus { outline: 1px solid #78c8cf; }
			#app .mcDialog textarea::placeholder { color: #a6bcc3; opacity: 1; }
			#app .mcDialog [hidden], #app #yaml_content [hidden], #mcGateway [hidden] { display: none; }
			#app .mcDialog .mcError, #app #mcRuntimeStatus.mcError { color: #ffcf8c; }
			#app .mcDialog.mcMessage, #app .mcDialog.mcCompact { width: min(460px, 94vw); }
			#app .mcMessage p { white-space: pre-line; font-size: 15px; }
			#app #mcSectionBar { color: #d0e1e5; font-size: 13px; }
			#app #mcSection { width: 185px; max-width: 65%; }
			#app #mcRulesOption:not([hidden]) { display: block; }
			#app #mcRuntimeStatus { padding: 12px; margin: 0; font-size: 14px; }
			#app #mcRuntimeRetry { margin: 0 12px 12px; }
			#app #yaml_content1 { height: 645px; }
			#mcGateway p { color: #d0e1e5; margin: 6px 0; line-height: 1.6; }
			#app #mcGatewayToken:not([hidden]) { display: flex; align-items: center; gap: 6px; margin: 8px 0 4px; max-width: 454px; }
			#app #mcGatewayToken .ks_btn { flex: none; width: 46px; height: 29px; min-width: 0; padding: 0 3px; }
			#app #mcGatewayToken #mcTokenCopy { width: 54px; }
			#app #mcGatewayKey {
				flex: 1; min-width: 0; box-sizing: border-box; height: 29px; padding: 0 9px;
				border-radius: 4px; border: 1px solid #718b94; background: #22343a; color: #e5f2f4;
				font: 11px/27px Menlo, Consolas, monospace; outline: none; box-shadow: none;
			}
			#app #mcGatewayKey:focus { border-color: #78dacf; }
			#app #mcGatewayKey::selection { background: #386d74; color: white; }
			#app .mcMainActions { display: flex; align-items: center; justify-content: flex-end; gap: 5px; min-height: 30px; }
			#app #clashimport #subscribe[hidden] { display: none; }
			#app #clashimport .mcImport { display: flex; align-items: center; gap: 7px; margin: 4px 0; max-width: 440px; }
			#app #clashconfig { flex: 1; width: 0; min-width: 0; }
			#app #clashimport .mcImport .ks_btn { flex: none; }
			#app #clashimport .mcImportNote { color: gold; margin-left: 8px; white-space: nowrap; }
			#app #subscribe #merlinclash_sub_links {
				width: 100%; height: 54px; padding: 7px 9px; box-sizing: border-box; resize: vertical;
				color: #fff; font: 12px/1.5 Arial, sans-serif; border: 1px solid #82949a;
			}
			#app #subscribe #merlinclash_sub_links::placeholder, #app #subscribe #merlinclash_sub_rename::placeholder { color: #cbd9dc; opacity: 1; }
			#app #subscribe .mcSubForm { max-width: 440px; display: grid; gap: 9px; margin: 7px 0; }
			#app #subscribe .mcSubForm label { display: flex; gap: 10px; align-items: center; white-space: nowrap; margin: 0; }
			#app #subscribe .mcSubForm input, #app #subscribe .mcSubForm select { flex: 1; min-width: 0; margin: 0; }
			#app #subscribe .mcSubForm span { width: 60px; flex: none; }
			#app #subscribe .mcSubForm a { cursor: pointer; flex: none; white-space: nowrap; }
		</style>
		<script language="JavaScript" type="text/javascript" src="/js/jquery.js"></script>
		<script language="JavaScript" type="text/javascript" src="/js/httpApi.js"></script>
		<script language="JavaScript" type="text/javascript" src="/state.js"></script>
		<script language="JavaScript" type="text/javascript" src="/general.js"></script>
		<script language="JavaScript" type="text/javascript" src="/popup.js"></script>
		<script language="JavaScript" type="text/javascript" src="/help.js"></script>
		<script language="JavaScript" type="text/javascript" src="/validator.js"></script>
		<script language="JavaScript" type="text/javascript" src="/client_function.js"></script>
		<script language="JavaScript" type="text/javascript" src="/js/table/table.js"></script>
		<script language="JavaScript" type="text/javascript" src="/res/mc-menu.js"></script>
		<script language="JavaScript" type="text/javascript" src="/res/softcenter.js"></script>
		<script src="/res/merlinclash-editor.js"></script>
		<script src="/res/merlinclash-traffic.js"></script>
		<link rel="stylesheet" href="/res/merlinclash-traffic.css">
		<script>
			// 全局变量声明
			var db_merlinclash = {};
			var db_merlinclash_tmp = {};
			var _responseLen;
			var x = 5;
			var noChange = 0;
			var node_max = 0;
			var acl_node_max = 0;
			var nokpacl_node_max = 0;
			var log_count = 0;
			var select_count = 0;
			var init_count = 0;
			var statusTimer, statusPending = false;
			var init_hostcount = 0;
			var init_aclcount = 0;
			var init_advancedcount = 0;
			var init_unblockcount = 0;
			var init_circount = 0;
			var init_cusrulecount = 0;
			var requestList = [];
			var queue_switch = true; // 默认进队列

			// 关闭按钮与标题并列，标题内容动态更新时保留按钮
			function mcAddDismiss(heading, close) {
				const bar = document.createElement("div");
				bar.className = "mcTitleBar";
				const button = E("mcDismissTemplate").content.firstElementChild.cloneNode(true);
				button.onclick = close;
				heading.before(bar);
				bar.append(heading, button);
				return button;
			}

			function mcPrompt(message, title, accept, cancel, action) {
				const dialog = E("mcMessageTemplate").content.firstElementChild.cloneNode(true);
				const [back, submit] = dialog.querySelectorAll("input");
				dialog.querySelector("h2").textContent = title;
				mcAddDismiss(dialog.querySelector("h2"), () => dialog.close());
				dialog.querySelector("p").textContent = message;
				back.hidden = !action;
				if (action) submit.value = action;
				dialog.onclose = function() {
					dialog.remove();
					if (!action || dialog.returnValue === submit.value) {
						if (accept) accept();
					} else if (cancel) cancel();
				};
				document.body.appendChild(dialog);
				dialog.showModal();
				(action ? back : submit).focus();
				return dialog;
			}

			function mcMessage(message, onClose, title = "操作提示") {
				mcPrompt(message, title, onClose);
			}

			function mcConfirm(message, accept, cancel, title = "确认操作", action = "确定") {
				mcPrompt(message, title, accept, cancel, action);
			}

			// 初始化函数
			function init() {
				// 复用底部关闭操作，保留编辑器的未保存提示和实时连接的清理逻辑
				document.querySelectorAll("dialog.mcDialog").forEach(dialog => {
					const close = dialog.querySelector("[data-mc-close]");
					mcAddDismiss(dialog.querySelector("h2"), () => close.click());
				});
				const dismissLog = mcAddDismiss(E("loading_block3"), dismissMCLog);
				dismissLog.title = "关闭日志窗口，任务会继续执行";
				dismissLog.setAttribute("aria-label", "关闭日志窗口");
				show_menu(menu_hook);
				$("a.ks_btn[role=button]").on("keydown", function(event) {
					if (event.key === " ") {
						event.preventDefault();
						if (!event.repeat) this.click();
					}
				});
				document.addEventListener("visibilitychange", function() {
					clearTimeout(statusTimer);
					if (!document.hidden && db_merlinclash.merlinclash_enable === "1") get_clash_status_front();
				});
				// 初始化获取Dbus值
				get_dbus_data();
				// 处理请求
				doRequest();
			}

			//队列处理请求，防止并发请求过多
		async function doRequest() {
			var i = 0;
			var isRequest = false;

			for (i = 0; i < requestList.length; i++) {
				var ajaxConfig = requestList[i];

				// 判断是否需要显示加载遮罩
				var shouldShowMask = (!ajaxConfig.data ||
					typeof ajaxConfig.data !== 'string' ||
					!ajaxConfig.data.includes('clash_status')) &&
				!ajaxConfig.url.includes('log');

				if (shouldShowMask) {
					$("#loadingMask").show();
				}

				try {
					await $.ajax(ajaxConfig);
				} catch (e) {
					console.log('捕获到异常啦', e);
				}

				// 移出队列
				requestList.splice(i, 1);
				isRequest = true;
			}

			if (isRequest) {
				console.log('请求队列处理完了~');
				$("#loadingMask").hide();
			}

			setTimeout('doRequest();', 50); // 写入定时器
		}

		//请求加入队列
		 function intoQueue(ajaxConfig) {
			// 只有请求路由器的才进队列
			if (ajaxConfig.url.startsWith('/')) {
				if (queue_switch) {
					requestList.push(ajaxConfig);
				} else {
					$.ajax(ajaxConfig);
				}
			} else {
				$.ajax(ajaxConfig);
			}
		}



	// 初始化表单数据
	function initializeFormData() {
		// 复选框字段列表
		const checkboxFields = [
		"merlinclash_enable", "merlinclash_set_watchdog_sw", "merlinclash_set_chnroute_sw",
		"merlinclash_ipt_proxyrouter_sw","merlinclash_ipt_proxyiot_sw","merlinclash_dns_proxydns_sw",
		"merlinclash_dns_cleardns_sw", "merlinclash_set_mixport_sw", "merlinclash_dns_sniffer_sw","merlinclash_dns_dnshijack_sw","merlinclash_dns_coverage_sw",
		"merlinclash_set_tcpcon_sw", "merlinclash_ipt_closeproxy_sw",
		"merlinclash_set_logcheck_sw", "merlinclash_set_startdelay_sw",
		"merlinclash_set_tolerance_sw", "merlinclash_set_interval_sw",
		"merlinclash_bak_set", "merlinclash_bak_yaml", "merlinclash_bak_rule", "merlinclash_bak_dns",  "merlinclash_bak_db","merlinclash_bak_acl"
		];

		// 批量设置复选框
		checkboxFields.forEach(field => {
			const element = E(field);
			if (element) {
				element.checked = db_merlinclash[field] == "1";
			}
		});

		// 特殊处理IPv6开关
		E("merlinclash_ipt_ipv6_sw").checked = db_merlinclash["merlinclash_ipt_ipv6_sw"] == "1";

		// 特殊处理队列开关
		if (db_merlinclash["merlinclash_set_queue_sw"] === undefined) {
			E("merlinclash_set_queue_sw").checked = true;
		} else {
			queue_switch = db_merlinclash["merlinclash_set_queue_sw"] == "1";
			E("merlinclash_set_queue_sw").checked = queue_switch;
		}

		// 初始化输入字段
		const inputFields = [
		{ field: "merlinclash_dns_fakeip_server", decode: false },
		{ field: "merlinclash_set_tolerance_val", decode: false },
		{ field: "merlinclash_set_interval_val", decode: false },
		{ field: "merlinclash_nokpacl_method", decode: false },
		{ field: "merlinclash_sub_links", decode: true },
		{ field: "merlinclash_set_dashboard_password", decode: false },
		{ field: "merlinclash_sub_useragent", decode: true },
		{ field: "merlinclash_set_logcheck_val", decode: false },
		// { field: "merlinclash_ipt_routingmark_val", decode: false },
		{ field: "merlinclash_set_startdelay_val", decode: false },
		];

		inputFields.forEach(({ field, decode }) => {
			if (db_merlinclash[field]) {
				let value = db_merlinclash[field];
				if (decode) {
					value = Base64.decode(value);
				}
				E(field).value = value;
			}
		});

		// 特殊处理的字段（需要Base64解码和URI解码）
		// const specialFields = [
		// { field: "merlinclash_uploadiniurl", decode: true, uriDecode: true }
		// ];

		// specialFields.forEach(({ field, decode, uriDecode }) => {
		// 	if (db_merlinclash[field]) {
		// 		let value = db_merlinclash[field];
		// 		if (decode) {
		// 			value = Base64.decode(value);
		// 		}
		// 		if (uriDecode) {
		// 			value = decodeURIComponent(value);
		// 		}
		// 		E(field).value = value;
		// 	}
		// });
	}

	// 初始化单选按钮
	function initializeRadioButtons() {
		const radioGroups = [
		{ name: "dnsplan", field: "merlinclash_dns_type" },
			// { name: "dnshijack", field: "merlinclash_dns_dnshijack_sw" },
			{ name: "cusruleplan", field: "merlinclash_acl_plan" }
			];

			radioGroups.forEach(group => {
				if (db_merlinclash[group.field]) {
					$(`input:radio[name='${group.name}'][value='${db_merlinclash[group.field]}']`).attr('checked', 'true');
				}
			});

		// 特殊处理tproxy模式
		if (db_merlinclash["merlinclash_ipt_tproxy_type"]) {
			$(`input:radio[name='tproxymode'][value='${db_merlinclash["merlinclash_ipt_tproxy_type"]}']`).attr('checked', 'true');
		}
	}

	// 初始化下拉选择框
	function initializeSelectOptions() {
		const selectFields = [
		"merlinclash_select_clash_restart", "merlinclash_select_clash_restart_day",
		"merlinclash_select_clash_restart_week", "merlinclash_select_clash_restart_hour",
		"merlinclash_select_clash_restart_minute", "merlinclash_select_clash_restart_minute_2"
		];

		selectFields.forEach(field => {
			if (db_merlinclash[field]) {
				$(`#${field}`).find(`option[value='${db_merlinclash[field]}']`).attr("selected", "selected");
			}
		});
	}

	// 处理版本特定功能
	function handleVersionSpecificFeatures() {
		const tproxyElements = ["tproxy"];

		tproxyElements.forEach(elementId => {
			const element = document.getElementById(elementId);
			if (element) {
				element.style.display = "";
			}
		});
	}

	// 处理条件显示
	function handleConditionalDisplay() {
		// 条件显示规则
		const displayRules = [
		{ condition: "merlinclash_enable", element: "merlinclash_restart" },
		{ condition: "merlinclash_set_mixport_sw", element: "ip_state" },
		{ condition: "merlinclash_dns_coverage_sw", element: "dns_custom" },
		// { condition: "merlinclash_ipt_proxyrouter_sw", element: "mark_value" },
		// 添加reverse标志,表示逻辑取反
		{ condition: "merlinclash_ipt_closeproxy_sw", element: "tproxy_seting", reverse: true },
		];

			displayRules.forEach(rule => {
				const element = document.getElementById(rule.element);
				if (element) {
				// 如果有reverse标志，则逻辑取反
				if (rule.reverse) {
					element.style.display = db_merlinclash[rule.condition] == "1" ? "none" : "";
				} else {
					element.style.display = db_merlinclash[rule.condition] == "1" ? "" : "none";
				}
			}
		});
		// DNS FakeIP黑名单特殊处理
		const dnsFakeipElement = document.getElementById("dns_fakeipblack");
		if (dnsFakeipElement) {
			dnsFakeipElement.style.display = db_merlinclash["merlinclash_dns_type"] == "fi" ? "" : "none";
		}

		const ipv6Element = document.getElementById("clash_ipv6");
		if (ipv6Element) {
            const proxyMode = db_merlinclash["merlinclash_ipt_tproxy_type"];
        if (proxyMode === "closed" || proxyMode === "udp") {
            ipv6Element.style.display = "none";
        } else if (proxyMode === "tcp" || proxyMode === "tcpudp") {
            ipv6Element.style.display = "";
        }
		}

	}

	// 固件可能在 Base64 规则字段里返回原始制表符，导致整份设置无法解析
	function filterAclTabs(text) {
		return text.replace(/"merlinclash_acl_(?:type|content|lianjie)_\d+"\s*:\s*"[^"]*"/g,
			function(field) { return field.replace(/\t/g, ""); });
	}

	function get_dbus_data() {
		$.ajax({
			type: "GET",
			url: "/_api/merlinclash",
			dataType: "json",
			error: function() {
				$("#merlinclash_version_show").text("读取设置失败，请刷新页面");
				$("#mcApplyResult").text("未能载入插件设置，请检查软件中心接口").addClass("mc-warning");
			},
			dataFilter: filterAclTabs,
			async: false,
			success: function(data) {
				// 初始化DBUS数据
				db_merlinclash = data.result[0];

				// 定时作业下拉数据
				load_cron_params();

				// 开始处理数据
				initializeFormData();
				initializeRadioButtons();
				initializeSelectOptions();
				handleVersionSpecificFeatures();
				handleConditionalDisplay();

				// 复制数据到临时变量
				$.each(db_merlinclash, (k, v) => {
					db_merlinclash_tmp[k] = v;
				});

				if (E("merlinclash_enable").checked) {
					merlinclash.checkIP();
				}

				// 定时作业下拉切换显示
				show_job();
				// 版本检查
				version_show();
				// 栏目点击切换
				toggle_func();
				// 下拉框获取配置文件名
				yaml_select();
				// 获取相关状态
				get_clash_status_front();

			}
		});
	}

	var yamlsel_tmp2;
	function selectlist_rebuild() {
		db_merlinclash["merlinclash_action"] = 34;
		push_data("clash_rebuild.sh", "rebuild",  db_merlinclash);
	}
	function hot_off_mc(){
		db_merlinclash["merlinclash_action"] = 42;
		push_data("clash_rebuild.sh", "hot_off_mc",  db_merlinclash);
	}
	function cool_off_mc(){
		mcConfirm('路由器即将重启，你确定要冷关闭吗？', function() {
			$("#log_content3").attr("rows", "20");
			db_merlinclash["merlinclash_action"] = 43;
			push_data("clash_rebuild.sh", "cool_off_mc", db_merlinclash);
			return true;

		});
	}
	//启动按钮
	function apply(smart) {
		if ($("#mcSmartApply").is('[aria-disabled="true"]')) return false;
		if (smart && E("merlinclash_set_yamlsel_start").value !== db_merlinclash_tmp.merlinclash_set_yamlsel_start) {
			mcMessage("当前配置仍在运行，如需切换，请点击「重启&保存」");
			return false;
		}

		if(!$.trim($('#merlinclash_dns_fakeip_server').val())){
			mcMessage("黑名单设备DNS服务器不能为空！");
			if (!smart) E("merlinclash_enable").checked = false;
			return false;
		}
		if(!$.trim($('#merlinclash_set_yamlsel_start').val())){
			mcMessage("必须选择一个配置文件！");
			if (!smart) E("merlinclash_enable").checked = false;
			return false;
		}
		var radio = document.getElementsByName("dnsplan").innerHTML = getradioval(1);
		var cusrulesel = document.getElementsByName("cusruleplan").innerHTML = getradioval(8);

		var tproxymodesel = document.getElementsByName("tproxymode").innerHTML = getradioval(4);
		db_merlinclash["merlinclash_enable"] = E("merlinclash_enable").checked ? '1' : '0';
		db_merlinclash["merlinclash_set_watchdog_sw"] = E("merlinclash_set_watchdog_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_ipt_ipv6_sw"] = E("merlinclash_ipt_ipv6_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_set_chnroute_sw"] = E("merlinclash_set_chnroute_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_dns_proxydns_sw"] = E("merlinclash_dns_proxydns_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_ipt_proxyrouter_sw"] = E("merlinclash_ipt_proxyrouter_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_ipt_proxyiot_sw"] = E("merlinclash_ipt_proxyiot_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_dns_cleardns_sw"] = E("merlinclash_dns_cleardns_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_dns_dnshijack_sw"] = E("merlinclash_dns_dnshijack_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_dns_coverage_sw"] = E("merlinclash_dns_coverage_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_dns_sniffer_sw"] = E("merlinclash_dns_sniffer_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_set_tcpcon_sw"] = E("merlinclash_set_tcpcon_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_dns_fakeip_server"] = E("merlinclash_dns_fakeip_server").value;
		db_merlinclash["merlinclash_set_dashboard_password"] = E("merlinclash_set_dashboard_password").value;
		db_merlinclash["merlinclash_dns_type"] = radio;
		db_merlinclash["merlinclash_acl_plan"] = cusrulesel;
		db_merlinclash["merlinclash_ipt_tproxy_type"] = tproxymodesel;
		db_merlinclash["merlinclash_sub_links"] = Base64.encode(E("merlinclash_sub_links").value);
		// //URL编码后再传入后端
		db_merlinclash["merlinclash_set_queue_sw"] = E("merlinclash_set_queue_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_set_logcheck_sw"] = E("merlinclash_set_logcheck_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_set_startdelay_sw"] = E("merlinclash_set_startdelay_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_set_tolerance_sw"] = E("merlinclash_set_tolerance_sw").checked ? '1' : '0';
		db_merlinclash["merlinclash_set_interval_sw"] = E("merlinclash_set_interval_sw").checked ? '1' : '0';
		if(E("merlinclash_set_logcheck_sw").checked){
			if(!$.trim($('#merlinclash_set_logcheck_val').val())){
				mcMessage("检查日志重试次数功能开启，重试次数不能为空！");
				return false;
			}
		}
		if(E("merlinclash_set_startdelay_sw").checked){
			if(!$.trim($('#merlinclash_set_startdelay_val').val())){
				mcMessage("开机自启推迟功能开启，秒数不能为空！");
				return false;
			}
		}
		// if(E("merlinclash_ipt_proxyrouter_sw").checked){
		// 	if(!$.trim($('#merlinclash_ipt_routingmark_val').val())){
		// 		mcMessage("路由流量标记不能为空！");
		// 		return false;
		// 	}
		// }
		// db_merlinclash["merlinclash_ipt_routingmark_val"] = E("merlinclash_ipt_routingmark_val").value;
		db_merlinclash["merlinclash_set_logcheck_val"] = E("merlinclash_set_logcheck_val").value;
		db_merlinclash["merlinclash_set_startdelay_val"] = E("merlinclash_set_startdelay_val").value;
		db_merlinclash["merlinclash_set_yamlsel_start"] = E("merlinclash_set_yamlsel_start").value;
		yamlsel_tmp1 = E("merlinclash_set_yamlsel_start").value;
		db_merlinclash["merlinclash_set_yamlsel_edit"] = E("merlinclash_set_yamlsel_edit").value;
		db_merlinclash["merlinclash_sub_updatecycle"] = E("merlinclash_sub_updatecycle").value;
		db_merlinclash["merlinclash_set_tolerance_val"] = E("merlinclash_set_tolerance_val").value;
		db_merlinclash["merlinclash_set_interval_val"] = E("merlinclash_set_interval_val").value;
		db_merlinclash["merlinclash_nokpacl_method"] = E("merlinclash_nokpacl_method").value;
		// 访问控制表加载完成后才读取其中的设置
		if (E("noKPACL_table")) {
			db_merlinclash["merlinclash_nokpacl_default_mode"] = E("merlinclash_nokpacl_default_mode").value;
			db_merlinclash["merlinclash_nokpacl_default_port"] = E("merlinclash_nokpacl_default_port").value;
			var tr = E("noKPACL_table").getElementsByTagName("tr");
			for (var i = 1; i < tr.length-1 ; i++) {
				var rowid2 = tr[i].getAttribute("id").split("_")[2];
				//console.log(rowid2);
				if (E("merlinclash_nokpacl_name_" + rowid2)){
					db_merlinclash["merlinclash_nokpacl_name_" + rowid2] = E("merlinclash_nokpacl_name_" + rowid2).value;
					db_merlinclash["merlinclash_nokpacl_mac_" + rowid2] = E("merlinclash_nokpacl_mac_" + rowid2).value;
					db_merlinclash["merlinclash_nokpacl_mode_" + rowid2] = E("merlinclash_nokpacl_mode_" + rowid2).value;
					db_merlinclash["merlinclash_nokpacl_port_" + rowid2] = E("merlinclash_nokpacl_port_" + rowid2).value;
				}else{

				}
			}
		}
		if (smart) {
			saveAndApply(getPushData());
			return;
		}
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "clash_yamltmp.sh", "params":[], "fields": ""};
		intoQueue({
			type: "POST",
			url: "/_api/",
			async: true,
			data: JSON.stringify(postData),
			success: function(response) {
				yamlsel_tmp2 = response.result;
				//更换配置文件，清空节点指定内容
				if(yamlsel_tmp2==null){
					yamlsel_tmp2=yamlsel_tmp1
				}
				if(yamlsel_tmp2!=yamlsel_tmp1){
					db_merlinclash["merlinclash_action"] = "1";
					db_merlinclash["merlinclash_set_yamlsel_startchange"] = "1";
				}
				if(yamlsel_tmp2 == yamlsel_tmp1){
					db_merlinclash["merlinclash_action"] = "1";
					db_merlinclash["merlinclash_set_yamlsel_startchange"] = "0";
				}
				push_data("clash_config.sh", "start",  getPushData());
			},
			error: function(){
				console.log("ERROR");
			}
		});
	}
	//过滤不需要提交的数据
	function getPushData(){
		var pushData = {};
		$.each(db_merlinclash, (k,v)=>{
			if(v != db_merlinclash_tmp[k]){
				pushData[k] = v;
			}
		})
		return pushData;
	}
	//push_data方法。调用实时日志显示
	function push_data(script, arg, obj, flag){
		if (!flag) showMCLoadingBar();
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": script, "params":[arg], "fields": obj};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response){
				if(response.result === "busy" || response.result === "failed"){
                    $("#LoadingBar").hide();
                    E("mcLogResume").hidden = true;
                    document.documentElement.style.overflow = "";
                    reportConfig(response);
                    mcMessage($("#mcApplyResult").text(), refreshpage);
                    return;
                }
                if(response.result == id){
                    if(flag && flag == "1"){
						refreshpage();
					}else if(flag && flag == "2"){
						//continue;
						//do nothing
					}else{
						get_realtime_log();
					}
				}
			}
		});
	}
	function tabSelect(w) {
		if (w !== 3) MCEditor.clearToken();
		trig=".show-btn" + w;
		for (var i = 0; i <= 10; i++) {
			$('.show-btn' + i).removeClass('active');
			$('#tablet_' + i).hide();
		}
		$('.show-btn' + w).addClass('active');
		$('#tablet_' + w).show();

		var id = parseInt(Math.random() * 100000000);
		var dbus_post={};
		dbus_post["merlinclash_trigger"] = db_merlinclash["merlinclash_trigger"] = trig;
		var postData = {"id": id, "method": "dummy_script.sh", "params":[], "fields": dbus_post};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response) {

			}
		});

	}
	function show_cirtag(){
		if(init_circount == 0){
			if(db_merlinclash["merlinclash_set_chnroute_sw"] == "1"){
				E("cirtag").innerHTML = "&nbsp;&nbsp;<em style='color: gold;'>规则总数：" + db_merlinclash["merlinclash_db_chnroute_num"] +"</em>";
			}else{
				E("cirtag").innerHTML = "";
			}
			init_circount = 1;
		}
	}
	function toggle_func() {
		//DNS编辑
		$(".show-btn0").click(
			function() {
				tabSelect(0);
				// $('#delallowneracls_button').hide();
			});
		//配置文件栏
		$(".show-btn1").click(
			function() {
				tabSelect(1);
				// $('#delallowneracls_button').hide();

			});
		//自定规则栏
		$(".show-btn2").click(
			function() {
				show_cirtag();
				if(init_aclcount == 0){
					refresh_acl_table();
					proxygroup_select();
					var cusrulesel = document.getElementsByName("cusruleplan").innerHTML = getradioval(8);
					CUSRULE_MODE(cusrulesel);
				}
				init_aclcount = 1;
				tabSelect(2);
				// $('#delallowneracls_button').show();
			});
		//访问控制栏
		$(".show-btn9").click(
			function() {
				if (!E("noKPACL_table")) {
					refresh_nokpacl_table();
				}
				tabSelect(9);
				// $('#delallowneracls_button').hide();
			});
		//高级模式栏
		$(".show-btn3").click(
			function() {
				init_advancedcount = 1;
				tabSelect(3);
                MCEditor.mcp("status");
				// $('#delallowneracls_button').hide();

			});
		//附加功能栏
		$(".show-btn4").click(
			function() {
				if(db_merlinclash["merlinclash_db_chnroute_updatetime"]){
					E("chnroute_updata_date").innerHTML = "<span style='color: gold'>上次更新时间："+db_merlinclash["merlinclash_db_chnroute_updatetime"]+"</span>";
				}
				tabSelect(4);
				// $('#delallowneracls_button').hide();
			});
		//当前配置栏
		$(".show-btn6").click(
			function() {
				yaml_view();
				tabSelect(6);
				// $('#delallowneracls_button').hide();


			});
		//日志记录栏
		$(".show-btn7").click(
			function() {
				if(log_count == 0){
					get_log();
				}
				log_count = 1;
				tabSelect(7);
				// $('#delallowneracls_button').hide();

			});
		//显示默认页
		if(db_merlinclash["merlinclash_trigger"]){
			var trig= db_merlinclash["merlinclash_trigger"];
		}else{
			var trig = ".show-btn0"
		}

		$(trig).trigger("click");

	}
	function get_clash_status_front() {
		clearTimeout(statusTimer);
		if (document.hidden || statusPending) return;
		if (db_merlinclash['merlinclash_enable'] != "1") {
			E("clash_state1").innerHTML = "内核启动时间 - " + "Waiting...";
			E("clash_state2").innerHTML = "内核进程 - " + "Waiting...";
			E("clash_state3").innerHTML = "实时守护进程 - " + "Waiting...";
			return false;
		}
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "clash_status.sh", "params":[], "fields": ""};
		//初始化完成获取简要数据，不获取全量数据
		if(init_count == 0){
			postData.params = [
			"init"
			];
		}else{
			postData.params = [
			"running"
			];
		}
		statusPending = true;
		intoQueue({
			type: "POST",
			url: "/_api/",
			async: true,
			data: JSON.stringify(postData),
			success: function(response) {
				if (init_count == 0){
					var arr = response.result.split("@");
					if (arr[0] == "" || arr[1] == "") {
						E("clash_state1").innerHTML = "内核启动时间 - " + "Waiting for first refresh...";
						E("clash_state2").innerHTML = "内核进程 - " + "Waiting for first refresh...";
						E("clash_state3").innerHTML = "实时守护进程 - " + "Waiting for first refresh...";
					} else {
						E("clash_state1").innerHTML = arr[9];
						E("clash_state2").innerHTML = arr[0];
						E("clash_state3").innerHTML = arr[1];
						yamlsel_tmp2 = arr[7];
						//获取后台返回的IP
						E("ip-ipipnet").innerHTML = arr[10];
						E("ip-ipapi").innerHTML = arr[11];
						E("http-baidu").innerHTML = arr[12] == "连通正常" ? '<span style="color:#6C0">连接正常</span>' :'<span style="color:#ff0000">连接失败</span>';
						E("http-google").innerHTML = arr[13] == "连通正常" ? '<span style="color:#6C0">连接正常</span>' :'<span style="color:#ff0000">连接失败</span>';
						//获取结束
						var port = arr[3];
						var protocol = location.protocol;
						var zashHref;
						var hostname = document.domain;
						if (hostname.indexOf('.kooldns.cn') != -1 || hostname.indexOf('.gd.ddnsto.com') != -1 || hostname.indexOf('.x.ddnsto.com') != -1 || hostname.indexOf('.ddnsto.com') != -1 || hostname.indexOf('.tocmcc.cn') != -1) {
							var protocol = location.protocol;
							if(hostname.indexOf('.kooldns.cn') != -1){
								hostname = hostname.replace('.kooldns.cn','-clash.kooldns.cn');
							}else if(hostname.indexOf('.gd.ddnsto.com') != -1){
								hostname = hostname.replace('.gd.ddnsto.com','-clash.gd.ddnsto.com');
							}else if(hostname.indexOf('.x.ddnsto.com') != -1){
								hostname = hostname.replace('.x.ddnsto.com','-clash.x.ddnsto.com');
							}else if(hostname.indexOf('.ddnsto.com') != -1){
								hostname = hostname.replace('.ddnsto.com','-clash.ddnsto.com');
							}else{
								hostname = hostname.replace('.tocmcc.cn','-clash.tocmcc.cn');
							}

							if(protocol == "https:")
							{
								port = 443;
							}else{
								port = 5000;
							}
							zashHref   =  protocol + '//' + hostname + "/ui/zashboard/#/setup?hostname=" + hostname + "&port=" + port + "&secret=" + arr[4] + "&disableTunMode=1";
						}else{
							zashHref   = "http://"+ location.hostname + ":" +arr[3]+ "/ui/zashboard/#/setup?hostname=" + location.hostname + "&port=" + arr[3] + "&secret=" + arr[4] + "&disableTunMode=1";
						}

						if (arr[2].indexOf("127.0.0.1:") === 0) {
                            $("#zash").text("控制器仅监听路由器本机");
                        } else $("#zash").html("<a type='button' style='vertical-align: middle; cursor:pointer;' class='ks_btn' href='" + zashHref + "' target='_blank' >访问 ZashBoard 面板</a>");
						E("clash_yamlsel").innerHTML = arr[5];
					}
					init_count = 1;
				} else {
					var arr = response.result.split("@");
					if (arr[0] == "" || arr[1] == "") {
						E("clash_state1").innerHTML = "内核启动时间 - " + "Waiting for first refresh...";
						E("clash_state2").innerHTML = "内核进程 - " + "Waiting for first refresh...";
						E("clash_state3").innerHTML = "实时守护进程 - " + "Waiting for first refresh...";
					} else {
						E("clash_state1").innerHTML = arr[2];
						E("clash_state2").innerHTML = arr[0];
						E("clash_state3").innerHTML = arr[1];
					}
				}
			},
			complete: function() {
				statusPending = false;
				if (!document.hidden) statusTimer = setTimeout(get_clash_status_front, 5000);
			}
		});
	}
	//----------------详细状态-----------------------------
    function reportConfig(response) {
        var messages = {
            reloaded: "已校验并热重载当前配置",
            unchanged: "设置已保存，运行配置无需更新",
            combined: "已重载配置并更新网络规则，核心未重启",
            network_applied: "已更新网络规则，核心未重启",
            sets_applied: "已更新转发或绕行列表，核心未重启",
            deferred: "已保存，启用透明代理后生效",
            dns_inactive: "已应用可用设置，当前配置未启用 DNS 监听，DNS 接管未生效",
            invalid_acl: "访问控制或 DNS 参数无效，请检查 IP、MAC 和端口后重新应用",
            invalid_list: "列表格式无效，请每行填写一个域名、IP 或网段",
            apply_failed: "网络更新失败，已恢复原运行状态，请检查设置后重新应用",
            saved: "校验通过，已保存，启动该配置后生效",
            stale: "配置已被其他操作更新，请重新打开后再编辑",
            local_only: "已保存插件设置，当前配置使用原文，未应用此项覆盖",
            template: "仅保存模板，启用后生效",
            restart: "已保存，当前改动需要点击「重启&保存」才能生效",
            dns_invalid: "DNS 模板合并失败，请检查当前模板的上游、锚点和 enhanced-mode",
            failed: "配置应用失败，本次更改未提交，请检查配置和核心状态",
            busy: "配置正在处理中，请稍后重试",
            uncertain: "未能确认恢复结果，请检查详细状态和运行日志"
        };
        var state = response && response.result;
        var message = messages[state] || "未收到应用结果，请检查详细状态";
        var ok = ["reloaded", "saved", "template", "restart", "local_only", "unchanged", "combined", "network_applied", "sets_applied", "deferred", "dns_inactive"].indexOf(state) >= 0;
        $("#mcApplyResult").text(message).toggleClass("mc-warning", !ok || ["restart", "deferred", "dns_inactive"].includes(state));
        return ok;
    }

    function saveAndApply(fields) {
        const button = $("#mcSmartApply");
        E("merlinclash_enable").disabled = true;
        E("merlinclash_set_yamlsel_start").disabled = true;
        const status = $("#mcApplyResult");
        button.attr("aria-disabled", "true");
        status.removeClass("mc-warning").text("正在保存设置并校验当前配置…");
        intoQueue({
            type: "POST", url: "/_api/", dataType: "json",
            data: JSON.stringify({id: Date.now() % 100000000, method: "clash_config.sh", params: ["smart"], fields}),
            success: function(response) {
                // 软件中心在调用脚本前已写入表单，运行状态以脚本返回为准
                Object.assign(db_merlinclash_tmp, fields);
                if (response.result === "failed") {
                    status.text("表单已保存，运行配置应用失败，请检查配置及详细状态后重试").addClass("mc-warning");
                } else {
                    reportConfig(response);
                }
            },
            error: function() { reportConfig(null); },
            complete: function() {
                button.removeAttr("aria-disabled");
                E("merlinclash_enable").disabled = false;
                E("merlinclash_set_yamlsel_start").disabled = false;
            }
        });
    }

    function close_proc_status() {
        E("detail_status").close();
    }

    function get_proc_status() {
        if (!E("detail_status").open) E("detail_status").showModal();
        MCTraffic.summary("");
        $("#proc_status").val("正在读取网络状态…");
        $("#mcDownload, #mcBundle").hide();
        var id = Date.now() % 100000000;
        function failed() { $("#proc_status").val("读取诊断失败，请刷新重试"); }
        intoQueue({
            type: "POST", url: "/_api/", dataType: "json",
            data: JSON.stringify({id: id, method: "clash_proc_status.sh", params: [], fields: ""}),
            error: failed,
            success: function(response) {
                if (response.result != id) return failed();
                intoQueue({
                    url: "/_temp/clash_proc_status.txt", type: "GET", cache: false, dataType: "text",
                    error: failed,
                    success: function(text) {
                        $("#proc_status").val(text).scrollTop(0).scrollLeft(0);
                        MCTraffic.summary(text);
                        $("#mcDownload, #mcBundle").show();
                    }
                });
            }
        });
    }

	function toggleSubscription(button) {
		const row = E("subscribe");
		row.hidden = !row.hidden;
		button.setAttribute("aria-expanded", String(!row.hidden));
		button.textContent = row.hidden ? "在线订阅" : "收起订阅";
	}

	// 每个配置对应一个完整的订阅文件
	function get_online_yaml3(action) {
		const name = E("merlinclash_sub_rename").value.trim();
		const link = E("merlinclash_sub_links").value.trim();
		if (!/^[a-zA-Z0-9]{1,20}$/.test(name)) {
			mcMessage("订阅名称请使用 1 至 20 位字母或数字");
			return false;
		}
		if (!/^https?:\/\/[^\s|<>]+$/.test(link)) {
			mcMessage("请填写一个 HTTP 或 HTTPS 的 Clash YAML 地址，多个订阅请分开添加");
			return false;
		}
		const fields = {
			merlinclash_sub_links: Base64.encode(link),
			merlinclash_sub_rename: name,
			merlinclash_action: 2,
			merlinclash_sub_updatecycle: E("merlinclash_sub_updatecycle").value,
			merlinclash_sub_useragent: Base64.encode(E("merlinclash_sub_useragent").value.trim())
		};
		Object.assign(db_merlinclash, fields);
		push_data("clash_subscribe.sh", action, fields);
	}

	//------------------------------------导出全局数据 BEGIN--------------------------------------------
	function downloadExport(response, name) {
		const file = response.result;
		const match = typeof file === "string" && file.match(/^mc-[0-9a-f]{32}-(.+)$/);
		if (!match || match[1] !== name) {
			mcMessage("导出失败，请查看插件日志");
			return;
		}
		const link = document.createElement("a");
		link.href = "/_temp/" + file;
		link.download = name;
		link.click();
	}

	function down_clashdata(arg) {
		var id = parseInt(Math.random() * 100000000)
		var dbus_post = {};
		dbus_post["merlinclash_bak_set"] = db_merlinclash["merlinclash_bak_set"] = E("merlinclash_bak_set").checked ? '1' : '0';
		dbus_post["merlinclash_bak_acl"] = db_merlinclash["merlinclash_bak_acl"] = E("merlinclash_bak_acl").checked ? '1' : '0';
		dbus_post["merlinclash_bak_yaml"] = db_merlinclash["merlinclash_bak_yaml"] = E("merlinclash_bak_yaml").checked ? '1' : '0';
		dbus_post["merlinclash_bak_rule"] = db_merlinclash["merlinclash_bak_rule"] = E("merlinclash_bak_rule").checked ? '1' : '0';
		dbus_post["merlinclash_bak_dns"] = db_merlinclash["merlinclash_bak_dns"] = E("merlinclash_bak_dns").checked ? '1' : '0';
		dbus_post["merlinclash_bak_db"] = db_merlinclash["merlinclash_bak_db"] = E("merlinclash_bak_db").checked ? '1' : '0';
		var postData = {"id": id, "method": "clash_backup.sh", "params":[arg], "fields": dbus_post };
		intoQueue({
			type: "POST",
			url: "/_api/",
			async: true,
			cache:false,
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response) {
				downloadExport(response, "mc_backup.tar.gz");
			},
			error: function() {
				mcMessage("未收到路由器响应，请重试");
			}
		});
	}
	function upload_clashdata() {
		if(!$.trim($('#clashdata').val())){
			mcMessage("请先选择文件");
			return false;
		}
		mcConfirm('请确保备份文件合法！仍要上传备份吗？', function() {
			var filename = $("#clashdata").val();
			filename = filename.split('\\');
			filename = filename[filename.length - 1];
			var lastindex = filename.lastIndexOf('.')
			filelast = filename.substring(lastindex)
			if (filelast != ".gz" ) {
				console.log(filename);
				console.log(filelast);
				mcMessage('上传文件格式不正确！');

				return false;
			}
			E('clashdata_info').style.display = "none";
			var formData = new FormData();
			formData.append("mc_backup.tar.gz", $('#clashdata')[0].files[0]);
			intoQueue({
				url: '/_upload',
				type: 'POST',
				cache: false,
				data: formData,
				processData: false,
				contentType: false,
				complete: function(res) {
					if (res.status == 200) {
						E('clashdata_info').style.display = "block";
						restore_clash_data("restore");
					}
				}
			});
			return true;
		});
	}
	function restore_clash_data(action) {
		showMCLoadingBar();
		var dbus_post = {};
		var id = parseInt(Math.random() * 100000000);
		dbus_post["merlinclash_bak_set"] = db_merlinclash["merlinclash_bak_set"] = E("merlinclash_bak_set").checked ? '1' : '0';
		dbus_post["merlinclash_bak_acl"] = db_merlinclash["merlinclash_bak_acl"] = E("merlinclash_bak_acl").checked ? '1' : '0';
		dbus_post["merlinclash_bak_yaml"] = db_merlinclash["merlinclash_bak_yaml"] = E("merlinclash_bak_yaml").checked ? '1' : '0';
		dbus_post["merlinclash_bak_rule"] = db_merlinclash["merlinclash_bak_rule"] = E("merlinclash_bak_rule").checked ? '1' : '0';
		dbus_post["merlinclash_bak_dns"] = db_merlinclash["merlinclash_bak_dns"] = E("merlinclash_bak_dns").checked ? '1' : '0';
		dbus_post["merlinclash_bak_db"] = db_merlinclash["merlinclash_bak_db"] = E("merlinclash_bak_db").checked ? '1' : '0';
		dbus_post["merlinclash_action"] = db_merlinclash["merlinclash_action"] = 27;
		push_data("clash_backup.sh", action,  dbus_post);
	}
	//------------------------------------------删除配置 BEGIN--------------------------------------
	function del_yaml_sel(action) {
		var dbus_post = {};
		if(!$.trim($('#merlinclash_set_yamlsel_edit').val())){
			mcMessage("配置文件不能为空！");
			return false;
		}
		if(E("merlinclash_set_yamlsel_edit").value == db_merlinclash["merlinclash_set_yamlsel_start"] && E("clash_state2").innerHTML != "内核进程 - " + "Waiting..."){
			mcMessage("选择的配置文件为当前使用文件，不予删除！");
			return false;
		}
		dbus_post["merlinclash_set_yamlsel_edit"] = db_merlinclash["merlinclash_set_yamlsel_edit"] = (E("merlinclash_set_yamlsel_edit").value);
		dbus_post["merlinclash_action"] = db_merlinclash["merlinclash_action"] = "4"
		push_data("clash_delyamlsel.sh", action, dbus_post);
	}
	//------------------------------------------更新配置--------------------------------------
	function update_yaml_sel(action) {
		var dbus_post = {};
		if(!$.trim($('#merlinclash_set_yamlsel_edit').val())){
			mcMessage("配置文件不能为空！");
			return false;
		}
		dbus_post["merlinclash_set_yamlsel_edit"] = db_merlinclash["merlinclash_set_yamlsel_edit"] = (E("merlinclash_set_yamlsel_edit").value);
		dbus_post["merlinclash_action"] = db_merlinclash["merlinclash_action"] = "2"
		push_data("clash_subscribe.sh", "update",  dbus_post);
	}
    function yaml_view() { MCEditor.runtime(); }
	//日志获取
	function get_log() {
		intoQueue({
			url: '/_temp/merlinclash_log.txt',
			type: 'GET',
			dataType: 'html',
			async: true,
			cache:false,
			success: function(response) {
				var retArea = E("log_content1");
				if (response.search("BBABBBBC") != -1) {
					retArea.value = response.replace("BBABBBBC", " ");
					var pageH = parseInt(E("FormTitle").style.height.split("px")[0]);
					// if(pageH){
					// 	autoTextarea(E("log_content1"), 0, (pageH - 308));
					// }else{
					// 	autoTextarea(E("log_content1"), 0, 980);
					// }
					return true;
				}
				if (_responseLen == response.length) {
					noChange++;
				} else {
					noChange = 0;
				}
				if (noChange > 5) {
					return false;
				} else {
					setTimeout("get_log();", 300);
				}
				retArea.value = response;
				_responseLen = response.length;
			},
			error: function(xhr) {
				E("log_content1").value = "获取日志失败！";
			}
		});
	}
	// 日志未结束时只收起窗口，不触发原来的刷新页面操作
	function dismissMCLog() {
		if (E("ok_button").style.display !== "none") {
			hideMCLoadingBar();
			return;
		}
		E("LoadingBar").style.visibility = "hidden";
		document.documentElement.style.overflow = "";
		E("mcLogResume").hidden = false;
		E("mcLogResume").focus();
	}

	function resumeMCLog() {
		E("mcLogResume").hidden = true;
		document.documentElement.style.overflow = "hidden";
		E("LoadingBar").style.visibility = "visible";
		E("loadingBarBlock").querySelector(".mcDismiss").focus();
	}

	function count_down_close1() {
		if (x == "0") {
			hideMCLoadingBar();
		}
		if (x < 0) {
			E("ok_button1").value = "手动关闭"
			return false;
		}
		E("ok_button1").value = "自动关闭（" + x + "）"
		--x;
		setTimeout("count_down_close1();", 1000);
	}
	function get_realtime_log() {
		intoQueue({
			url: '/_temp/merlinclash_log.txt',
			type: 'GET',
			async: true,
			cache: false,
			dataType: 'text',
			success: function(response) {
				var retArea = E("log_content3");
				if (response.search("BBABBBBC") != -1) {
					retArea.value = response.replace("BBABBBBC", " ");
					E("ok_button").style.display = "";
					retArea.scrollTop = retArea.scrollHeight;
					if (!E("mcLogResume").hidden) {
						E("mcLogResume").value = "任务结束 · 查看日志";
					} else if (response.includes("[启动耗时]")) {
						// 仅完整启动成功时缩短倒计时，失败保留日志供排查
						if (response.includes("开启MerlinClash成功")) {
							x = 1;
							count_down_close1();
						} else {
							E("ok_button1").value = "关闭";
						}
					} else {
						count_down_close1();
					}
					return true;
				}
				if (_responseLen == response.length) {
					noChange++;
				} else {
					noChange = 0;
				}
				if (noChange > 1000) {
					return false;
				} else {
					setTimeout("get_realtime_log();", 500);
				}
				retArea.value = response.replace("BBABBBBC", " ");
				retArea.scrollTop = retArea.scrollHeight;
				_responseLen = response.length;
			},
			error: function() {
				setTimeout("get_realtime_log();", 500);
			}
		});
	}
	function getradioval(sel_tmp) {
		const nameMap = {
			"1": "dnsplan",
			"2": "yamlsel",
			"4": "tproxymode",
			"8": "cusruleplan"
		};

		if (nameMap[sel_tmp]) {
			var radio = document.getElementsByName(nameMap[sel_tmp]);
			for(i = 0; i< radio.length; i++){
				if(radio[i].checked){
					return radio[i].value
				}
			}
		}
	}
	function reload_Soft_Center() {
		location.href = "/Module_Softcenter.asp";
	}
	function load_cron_params() {
		function addOptions(selectors, options) {
			selectors.forEach(selector => {
				options.forEach(option => {
					$(selector).append("<option value='"+option.value+"' >"+option.text+"</option>");
				});
			});
		}

		// 小时选项
		var hourOptions = [];
		for (var i = 0; i < 24; i++) {
			hourOptions.push({value: i, text: i + "时"});
		}
		addOptions(["#merlinclash_select_hour", "#merlinclash_select_clash_restart_hour"], hourOptions);

		// 分钟选项
		var minuteOptions = [];
		for (var i = 0; i < 61; i++) {
			minuteOptions.push({value: i, text: i + "分"});
		}
		addOptions(["#merlinclash_select_minute", "#merlinclash_select_clash_restart_minute"], minuteOptions);

		// 星期选项
		var weekOptions = [["1", "一"], ["2", "二"], ["3", "三"], ["4", "四"], ["5", "五"], ["6", "六"], ["7", "日"]].map(item => ({value: item[0], text: item[1]}));
		addOptions(["#merlinclash_select_week", "#merlinclash_select_clash_restart_week"], weekOptions);

		// 重启间隔选项
		var intervalOptions = [["2", "2分钟"], ["5", "5分钟"], ["10", "10分钟"], ["15", "15分钟"], ["20", "20分钟"], ["25", "25分钟"], ["30", "30分钟"], ["1", "1小时"], ["3", "3小时"], ["6", "6小时"], ["12", "12小时"]].map(item => ({value: item[0], text: item[1]}));
		addOptions(["#merlinclash_select_clash_restart_minute_2"], intervalOptions);

		// 日期选项
		var dayOptions = [];
		for (var i = 1; i < 32; i++) {
			dayOptions.push({value: i, text: i + "日"});
		}
		addOptions(["#merlinclash_select_day", "#merlinclash_select_clash_restart_day"], dayOptions);
	}
	function show_job() {
		const restartModeConfig = {
			"1": { hour: false, minute: false, day: false, week: false, minute2: false },
			"2": { hour: true, minute: true, day: false, week: false, minute2: false },
			"3": { hour: true, minute: true, day: false, week: true, minute2: false },
			"4": { hour: true, minute: true, day: true, week: false, minute2: false },
			"5": { hour: false, minute: false, day: false, week: false, minute2: true }
		};

		const mode = E("merlinclash_select_clash_restart").value;
		const config = restartModeConfig[mode] || restartModeConfig["1"];

		// 应用配置
		$('#merlinclash_select_clash_restart_hour').toggle(config.hour);
		$('#merlinclash_select_clash_restart_minute').toggle(config.minute);
		$('#merlinclash_select_clash_restart_day').toggle(config.day);
		$('#merlinclash_select_clash_restart_week').toggle(config.week);
		$('#merlinclash_select_clash_restart_minute_2').toggle(config.minute2);
	}
	function del_yaml_sel_change(obj) {
		var value = $(obj).find('option:selected').text();
		if (value.startsWith("AP_")) {
        document.getElementById("udpate_yaml_btn").style.display = "";
        } else {
        document.getElementById("udpate_yaml_btn").style.display = "none";
        }
	}

	function yaml_sel_change(obj) {
		const switching = E("merlinclash_enable").checked && obj.value && obj.value !== db_merlinclash_tmp.merlinclash_set_yamlsel_start;
		$("#mcApplyResult").text(switching ? "切换配置需要点击「重启&保存」，当前配置仍在运行" : "")
			.toggleClass("mc-warning", Boolean(switching));
		MCEditor.describe(obj.value);
	}

	//修改自定规则模式显示
	function CUSRULE_MODE(mode_tag) {
		if(mode_tag == "pro"){
			document.getElementById("merlinclash_cusrule_table").style.display="none"
			document.getElementById("delallowneracls_button").style.display="none"
			document.getElementById("merlinclash_acl_edit_content").style.display=""

		}else{
			document.getElementById("merlinclash_cusrule_table").style.display=""
			document.getElementById("delallowneracls_button").style.display=""
			document.getElementById("merlinclash_acl_edit_content").style.display="none"
		}
		var dbus_post={};
		dbus_post["merlinclash_acl_plan"] = db_merlinclash["merlinclash_acl_plan"] = mode_tag;
		push_data("dummy_script.sh", "", dbus_post, "2");
		// rule_tag = db_merlinclash["merlinclash_set_yamlsel_start"];
		if(init_cusrulecount == 0){
			var id = parseInt(Math.random() * 100000000);
			var dbus_post={};
			var postData = {"id": id, "method": "clash_getbasicyaml.sh", "params":[], "fields": dbus_post};
			intoQueue({
				type: "POST",
				cache:false,
				url: "/_api/",
				data: JSON.stringify(postData),
				dataType: "json",
				success: function(response) {
					// cusrule_view(rule_tag);
				}
			});
		}
		init_cusrulecount = 1;

	}

	//------------------------------------------本地上传clash二进制------------------------------------//
	function upload_clashbinary() {

		if(!$.trim($('#clashbinary').val())){
			mcMessage("请先选择二进制文件");
			return false;
		}
		mcConfirm('请确保二进制文件合法！仍要上传二进制吗？', function() {
			E('clashbinary_upload').style.display = "none";
			var uploadname = E("merlinclash_binary_type").value;
			var formData = new FormData();
			formData.append(uploadname, document.getElementById('clashbinary').files[0]);
			intoQueue({
				url: '/_upload',
				type: 'POST',
				cache: false,
				data: formData,
				processData: false,
				contentType: false,
				complete: function(res) {
					if (res.status == 200) {
						upload_binary(uploadname);
					}
				}
			});
			return true;
		});
	}
	function upload_binary(uploadname) {
		var dbus_post = {};
		action = dbus_post["merlinclash_action"] = db_merlinclash["merlinclash_action"] = "12"
		dbus_post["merlinclash_binary_type"] = db_merlinclash["merlinclash_binary_type"] = E("merlinclash_binary_type").value;
		push_data("clash_local_binary_upload.sh", action,  dbus_post);
		E('clashbinary_upload').style.display = "block";
	}
	//------------------------------------------本地上传配置------------------------------------//
	function upload_clashconfig() {
		var filename = $("#clashconfig").val();
		filename = filename.split('\\');
		filename = filename[filename.length - 1];
		var filelast = filename.split('.');
		filelast = filelast[filelast.length - 1];
		if (filename.length > 53) {
			mcMessage(filename + '上传文件的文件名超过53个字符，请修改');
			return false;
		}
		if (filelast != "yaml" && filelast != "yml") {
			mcMessage('上传文件格式非法！只支持 .yaml 或 .yml 文件');
			return false;
		}
		var reg = new RegExp("^[A-Za-z0-9_-]+$");
		//用.分割文件名
		var filenameCheck = filename.split('.');
		//大于2段说明文件名含"."直接报错，否则就用正则判断
		if (filenameCheck.length > 2 || !reg.test(filenameCheck[0]) ) {
			mcMessage("上传文件格式非法！仅支持字母、数字、下划线和短横线");
			return false;
		}
		E('clashconfig_info').style.display = "none";
		var formData = new FormData();

		formData.append(filename, document.getElementById('clashconfig').files[0]);

		intoQueue({
			url: '/_upload',
			type: 'POST',
			cache: false,
			data: formData,
			processData: false,
			contentType: false,
			complete: function(res) {
				if (res.status == 200) {
					upload_config(filename);
				}
			}
		});
	}

	//配置文件处理
	function upload_config(filename) {
		var dbus_post = {};
		dbus_post["merlinclash_action"] = db_merlinclash["merlinclash_action"] = "3"
		dbus_post["merlinclash_sub_upload_filename"] = db_merlinclash["merlinclash_sub_upload_filename"] = filename;
		push_data("clash_subscribe.sh", "upload",  dbus_post);
		E('clashconfig_info').style.display = "block";
		//20200713
		yaml_select();
	}
	//------------------------------------------本地上传配置 结束------------------------------------//


	function version_show() {
		if(!db_merlinclash["merlinclash_version"]) db_merlinclash["merlinclash_version"] = "0.0.0"
			$("#merlinclash_version_show").html("<a class='hintstyle'><i>插件版本：" + db_merlinclash['merlinclash_version'] + "</i></a>");
		$("#merlinclash_core_version").html("<span>【内核版本】：" + db_merlinclash['merlinclash_binary_ver'] + " </span></div></td>");
	}
	// function markdisplay(label) {
	// 	var A = {};
	// 	A = E(label).checked ? '1' : '0';
	// 	if(A == "1"){
	// 		document.getElementById("mark_value").style.display=""
	// 	}else{
	// 		document.getElementById("mark_value").style.display="none"
	// 	}
	// }

	// 判断字符串是否包含中文
	function hasChinese(str) {
		return /[\u4E00-\u9FA5]+/g.test(str)
	}

	//开启mixport开关
	function mixport_save() {
		var dbus_post = {};
		var id = parseInt(Math.random() * 100000000);
		if(E("merlinclash_set_mixport_sw").checked == false){
			mcConfirm("请先开启路由器防火墙，否则代理端口可能暴露在公网，导致他人使用你的代理流量\n重启插件后生效", function() {
				dbus_post["merlinclash_set_mixport_sw"] = db_merlinclash["merlinclash_set_mixport_sw"] = "1"
				push_data("dummy_script.sh", "", dbus_post, "2");
				return true;
			}, function() {
				E("merlinclash_set_mixport_sw").checked = false;
				return false;
			}, "开启 HTTP/SOCKS 代理端口？", "开启端口");
		}else{
			dbus_post["merlinclash_set_mixport_sw"] = db_merlinclash["merlinclash_set_mixport_sw"] = "0"
			push_data("dummy_script.sh", "", dbus_post, "2");
		}

	}

	//透明代理开关
	function tproxy_save() {
		var dbus_post = {};
		var id = parseInt(Math.random() * 100000000);
		if(E("merlinclash_ipt_closeproxy_sw").checked == false){
			mcConfirm("关闭后需要在应用或设备上手动设置 SOCKS/HTTP 代理\n重启插件后生效", function() {
				document.getElementById("tproxy_seting").style.display="none"
				dbus_post["merlinclash_ipt_closeproxy_sw"] = db_merlinclash["merlinclash_ipt_closeproxy_sw"] = "1";
				push_data("dummy_script.sh", "", dbus_post, "2");
				return true;
			}, function() {
				E("merlinclash_ipt_closeproxy_sw").checked = false;
				document.getElementById("tproxy_seting").style.display=""
				return false;
			}, "关闭透明代理？", "关闭透明代理");
		}else{
			document.getElementById("tproxy_seting").style.display="";
			dbus_post["merlinclash_ipt_closeproxy_sw"] = db_merlinclash["merlinclash_ipt_closeproxy_sw"] = "0";
			push_data("dummy_script.sh", "", dbus_post, "2");
		}

	}
	//DNS覆写开关
	function dns_coverage() {
		var dbus_post = {};
		var id = parseInt(Math.random() * 100000000);
		if(E("merlinclash_dns_coverage_sw").checked == false){
			if(!/^M.*_/.test(E("merlinclash_set_yamlsel_start").value)){
				dbus_post["merlinclash_dns_coverage_sw"] = db_merlinclash["merlinclash_dns_coverage_sw"] = "0";
				document.getElementById("dns_custom").style.display="none"
				push_data("dummy_script.sh", "", dbus_post, "2");
			}else{
				mcMessage("仅原始规则/自定义Yaml上传配置支持关闭DNS覆写\n（既非M*_开头的配置文件）\n\n请确保当前选择的启动配置文件正确");
				document.getElementById("dns_custom").style.display=""
				E("merlinclash_dns_coverage_sw").checked = true;
			}
		}else{
			dbus_post["merlinclash_dns_coverage_sw"] = db_merlinclash["merlinclash_dns_coverage_sw"] = "1";
			document.getElementById("dns_custom").style.display=""
			push_data("dummy_script.sh", "", dbus_post, "2");
		}

	}

	//DNS方案即时改变
	function dnsplan_change(dnsMode) {
		var dbus_post = {};
		var id = parseInt(Math.random() * 100000000);
		if(dnsMode == 'rh'){
			dbus_post["merlinclash_dns_type"] = db_merlinclash["merlinclash_dns_type"] = "rh";
			document.getElementById("dns_fakeipblack").style.display="none"
		}else if(dnsMode == 'fi'){
			dbus_post["merlinclash_dns_type"] = db_merlinclash["merlinclash_dns_type"] = "fi";
			document.getElementById("dns_fakeipblack").style.display=""
		}
		push_data("dummy_script.sh", "", dbus_post, "2");

	}
	function proxymode_change(proxyMode) {
        if(proxyMode != 'closed') {
            mcMessage("TProxy模块与以下路由功能冲突，请确认已经关闭！\n\n- AiProtection 网络神盾 -\n- Adaptive QoS 智能场景加速 -\n- Traffic Analyzer 流量分析 -");
        }
        var dbus_post = {};
        var id = parseInt(Math.random() * 100000000);
        const ipv6Element = document.getElementById("clash_ipv6");
        if(proxyMode == 'closed' || proxyMode == 'udp') {
			E("merlinclash_ipt_ipv6_sw").checked = false;
			dbus_post["merlinclash_ipt_ipv6_sw"] = db_merlinclash["merlinclash_ipt_ipv6_sw"] = E("merlinclash_ipt_ipv6_sw").value = "0";
            dbus_post["merlinclash_ipt_tproxy_type"] = db_merlinclash["merlinclash_ipt_tproxy_type"] = proxyMode;
            if(ipv6Element) {
                ipv6Element.style.display = "none";
            }
        } else if(proxyMode == 'tcp' || proxyMode == 'tcpudp') {
            dbus_post["merlinclash_ipt_tproxy_type"] = db_merlinclash["merlinclash_ipt_tproxy_type"] = proxyMode;
            if(ipv6Element) {
                ipv6Element.style.display = "";
            }
        }
        push_data("dummy_script.sh", "", dbus_post, "2");
	}
	//定时重启
	function clash_restart_save() {
		var dbus_post = {};
		var id = parseInt(Math.random() * 100000000);
		dbus_post["merlinclash_select_clash_restart"]	= db_merlinclash["merlinclash_select_clash_restart"] = E("merlinclash_select_clash_restart").value;
		dbus_post["merlinclash_select_clash_restart_day"]	= db_merlinclash["merlinclash_select_clash_restart_day"] = E("merlinclash_select_clash_restart_day").value;
		dbus_post["merlinclash_select_clash_restart_week"] = db_merlinclash["merlinclash_select_clash_restart_week"] = E("merlinclash_select_clash_restart_week").value;
		dbus_post["merlinclash_select_clash_restart_hour"] = db_merlinclash["merlinclash_select_clash_restart_hour"] = E("merlinclash_select_clash_restart_hour").value;
		dbus_post["merlinclash_select_clash_restart_minute"] = db_merlinclash["merlinclash_select_clash_restart_minute"] = E("merlinclash_select_clash_restart_minute").value;
		dbus_post["merlinclash_select_clash_restart_minute_2"] = db_merlinclash["merlinclash_select_clash_restart_minute_2"] = E("merlinclash_select_clash_restart_minute_2").value;
		var postData = {"id": id, "method": "clash_restart_regularly.sh", "params":[], "fields": dbus_post};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			error: function(xhr) {

			},
			success: function(response) {
				refreshpage();
			}
		});
	}
	//导出日志
	function outputlog(){
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "clash_outputlog.sh", "params":[], "fields": ""};
		intoQueue({
			type: "POST",
			async: true,
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response) {
				downloadExport(response, "clash_run.log");
			},
			error: function() {
				mcMessage("未收到路由器响应，请重试");
			}
		});
	}
	//通用编辑框
	function common_text_editor_open(type, title) {
		const configs = {
			sniffer: {file: "sniffercontent", doc: "sniff"},
			dns_rh: {file: "redirhost", doc: "dns"},
			dns_fi: {file: "fakeip", doc: "dns"},
			hosts: {file: "hosts", doc: "dns/hosts"},
			head: {file: "head", doc: "general"},
			acl: {file: "rule", doc: "rules", optional: true},
			ipt_black: {file: "ipsetproxyarround", optional: true},
			ipt_white: {file: "ipsetproxy", optional: true}
		};
		const config = configs[type];
		const modal = E("common_text_editor");
		const field = E("common_text_editor_text");
		const save = E("common_text_editor_save");
		const retry = E("mcTemplateRetry");
		const status = E("mcTemplateNotice");
		const hint = E("common_text_editor_content");
		const current = () => modal.open && modal.request === config;
		modal.request = config;
		modal.classList.add("mcCompact");
		E("common_text_editor_title").textContent = title;
		hint.textContent = !config.doc ? "每行填写一个 IP、网段或域名" :
			type === "acl" ? "每行一条规则，顶格填写，无需加短横线" :
			"本地 YAML 不套用插件模板，网络和防火墙改动需重启后生效";
		if (config.doc) {
			const link = document.createElement("a");
			link.href = "https://wiki.metacubex.one/config/" + config.doc + "/";
			link.target = "_blank";
			link.rel = "noopener";
			link.textContent = "Mihomo 帮助文档";
			hint.append("　", link);
		}
		field.placeholder = !config.doc ? "example.com\n192.0.2.1/32" :
			type === "acl" ? "DOMAIN,example.com,DIRECT\nDOMAIN-SUFFIX,example.org,手动选择" : "";
		field.value = "";
		field.hidden = save.hidden = retry.hidden = true;
		status.classList.remove("mcError");
		status.textContent = "正在读取…";
		status.hidden = false;
		retry.onclick = () => common_text_editor_open(type, title);
		save.onclick = () => common_text_editor_save(type);
		if (!modal.open) modal.showModal();

		function failed() {
			if (!current()) return;
			status.textContent = "无法读取" + title + "，请检查插件状态后重试";
			status.classList.add("mcError");
			retry.hidden = false;
			retry.focus();
		}
		function loaded(text) {
			if (!current()) return;
			if (typeof text !== "string") return failed();
			field.value = text;
			field.defaultValue = field.value;
			modal.classList.remove("mcCompact");
			field.hidden = save.hidden = false;
			status.hidden = true;
			field.setSelectionRange(0, 0);
			field.focus();
			field.scrollTop = 0;
		}
		const id = Date.now() % 100000000;
		intoQueue({
			type: "POST", url: "/_api/", dataType: "json",
			data: JSON.stringify({id, method: "clash_getbasicyaml.sh", params: [], fields: {}}),
			error: failed,
			success: function(response) {
				if (!current()) return;
				if (response.result != id) return failed();
				intoQueue({
					url: "/_temp/clash_" + config.file + ".txt",
					type: "GET", cache: false, dataType: "text", success: loaded,
					error: xhr => config.optional && xhr.status === 404 ? loaded("") : failed()
				});
			}
		});
	}

	function common_text_editor_close() {
		if (E("edit_node").disabled) return;
		const field = E("common_text_editor_text");
		function closeEditor() {
			E("common_text_editor").close();
			field.value = field.defaultValue = "";
		}
		if (!field.hidden && field.value !== field.defaultValue) {
			mcConfirm("关闭后将丢失未保存的修改", closeEditor, null, "放弃修改？", "放弃修改");
		} else {
			closeEditor();
		}
	}

	function common_text_editor_save(type) {
		//采取分段保存
		var dbus_post = {};
		var str = "";
		var n = 5000;
		var i = 0;
		var sr_content = E("common_text_editor_text").value;
		var check_chinese = false
		if(type == 'sniffer'){
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "sniffer";
		}else if(type == 'hosts'){
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "hosts";
		}else if(type == 'head'){
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "head";
		}else if(type == 'dns_rh'){
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "redirhost";
		}else if(type == 'dns_fi'){
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "fakeip";
		}else if(type == 'acl'){
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "acl";
		}else if(type == 'ipt_black'){
			check_chinese = true
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "iptblack";
		}else if(type == 'ipt_white'){
			check_chinese = true
			dbus_post["merlinclash_yamledit_tag"] = db_merlinclash["merlinclash_yamledit_tag"] = "iptwhite";
		}
		if (sr_content != "") {
			if(check_chinese){
				if(hasChinese(sr_content)){
					mcMessage("保存失败，请不要输入中文！");
					return false;
				}
			}
			str = Base64.encode(encodeURIComponent(sr_content));
			for (l = str.length; i < l / n; i++) {
				var a = str.slice(n * i, n * (i + 1));
				dbus_post[`merlinclash_yamledit_content_${i}`] = db_merlinclash[`merlinclash_yamledit_content_${i}`] = a;
			}
			dbus_post[`merlinclash_yamledit_content_count`] = db_merlinclash[`merlinclash_yamledit_content_count`] = i;
		} else {
			dbus_post[`merlinclash_yamledit_content_0`] = db_merlinclash[`merlinclash_yamledit_content_0`] = " ";
			dbus_post[`merlinclash_yamledit_content_count`] = db_merlinclash[`merlinclash_yamledit_content_count`] = 1;
		}
		const status = E("mcTemplateNotice");
		const controls = [E("common_text_editor_text"), E("common_text_editor_save"), E("edit_node"), E("common_text_editor").querySelector(".mcDismiss")];
		controls.forEach(control => control.disabled = true);
		status.hidden = false;
		status.textContent = "正在校验并保存…";
		status.classList.remove("mcError");
		function failed(message) {
			status.textContent = message;
			status.classList.add("mcError");
		}
		const id = Date.now() % 100000000;
		intoQueue({
			type: "POST", url: "/_api/", dataType: "json",
			data: JSON.stringify({id, method: "clash_yamlfilechange.sh", params: [], fields: dbus_post}),
			error: () => failed("未能确认保存结果，编辑内容已保留，请检查详细状态"),
			complete: () => controls.forEach(control => control.disabled = false),
			success: function(response) {
				const ok = reportConfig(response);
				const message = E("mcApplyResult").textContent;
				if (!ok) return failed(message);
				E("common_text_editor").close();
				mcMessage(message, type === "acl" ? refreshpage : null, "保存结果");
			}
		});
	}

    function getCurrentDateTime() {
		var date = new Date();
		var seperator1 = "-";
		var seperator2 = ":";
		var month = date.getMonth() + 1;
		var strDate = date.getDate();
		if (month >= 1 && month <= 9) {
			month = "0" + month;
		}
		if (strDate >= 0 && strDate <= 9) {
			strDate = "0" + strDate;
		}
		return date.getFullYear() + seperator1 + month + seperator1 + strDate
		+ " " + date.getHours() + seperator2 + date.getMinutes()
		+ seperator2 + date.getSeconds();
	}

	function chnroute_update(action) {
		mcConfirm("你确定要更新大陆白名单规则吗？", function() {
			const currentdate = getCurrentDateTime();
			$("#log_content3").attr("rows", "20");
			db_merlinclash.merlinclash_action = action;
			db_merlinclash.merlinclash_db_chnroute_updatetime = currentdate;
			push_data("clash_update_chnroute.sh", action, {
				merlinclash_action: action,
				merlinclash_db_chnroute_updatetime: currentdate
			});
			E("chnroute_updata_date").innerHTML = "<span style='color: gold'>上次更新时间：" + currentdate + "</span>";
		});
	}
	//----------------下拉框获取配置文件名BEGIN--------------------------
	function yaml_select(){
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "clash_getbasicyaml.sh", "params":[], "fields": ""};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response) {
				if(response.result == id){
					yaml_select_get();
				}
			}
		});
	}

	function yaml_select_get() {
		intoQueue({
			url: '/_temp/yamls.txt',
			type: 'GET',
			cache:false,
			dataType: 'text',
			success: function(response) {
				//按换行符切割
				var arr = response.split("\n");
				Myselect(arr);
			}
		});
	}
	var counts;
	counts=0;
    function Myselect(arr) {
        const start = E("merlinclash_set_yamlsel_start");
        const edit = E("merlinclash_set_yamlsel_edit");
        const active = db_merlinclash.merlinclash_set_yamlsel_start;
        const previous = edit.value || active;
        counts = arr.length;
        start.options.length = edit.options.length = 0;
        start.add(new Option("--请选择--", ""));
        edit.add(new Option("--请选择--", ""));
        for (const item of arr) {
            const name = item.trim();
            if (!name) continue;
            start.add(new Option(name, name, false, name === active));
            edit.add(new Option(name, name, false, name === previous));
        }
        del_yaml_sel_change(edit);
        MCEditor.describe(start.value);
    }

	//----------------------------proxy-group 下拉框部分代码BEGIN-------------------------//
	function proxygroup_select(){
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "clash_getproxygroup.sh", "params":[], "fields": ""};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response) {
				if(response.result == id){
					setTimeout("proxygroup_select_get();", 300);
					setTimeout("proxytype_select_get();", 300);
				}
			}
		});
	}
	function proxygroup_select_get() {
		intoQueue({
			url: '/_temp/proxygroups.txt',
			type: 'GET',
			cache:false,
			dataType: 'text',
			success: function(response) {
				//按换行符切割
				var arr = response.split("\n");
				Mypgselect(arr);
			}
		});
	}
	var pgcounts;
	pgcounts=0;
	function Mypgselect(arr){
		var i;
		pgcounts=arr.length;
		var pglist = arr;
		$("#merlinclash_acl_lianjie").append("<option value=''>--请选择--</option>");
		for(i=0;i<pglist.length-1;i++){
			var a=pglist[i];
			$("#merlinclash_acl_lianjie").append("<option value='"+a+"' >"+a+"</option>");
		}
	}
	function proxytype_select_get() {
		intoQueue({
			url: '/_temp/proxytype.txt',
			type: 'GET',
			cache:false,
			dataType: 'text',
			success: function(response) {
				//按换行符切割
				var arr = response.split("\n");
				Myptselect(arr);
			}
		});
	}
	var ptcounts;
	ptcounts=0;
	function Myptselect(arr){
		var i;
		ptcounts=arr.length;
		var ptlist = arr;
		$("#merlinclash_acl_type").append("<option value=''>--请选择--</option>");
		for(i=0;i<ptlist.length-1;i++){
			var a=ptlist[i];
			$("#merlinclash_acl_type").append("<option value='"+a+"' >"+a+"</option>");
		}
	}
	//----------------------------proxy-group下拉框部分代码END--------------------------//

	//----------------------------自定规则代码部分BEGIN--------------------------------------//
	function refresh_acl_table(q) {
		var db_acl;
		$.ajax({
			type: "GET",
			url: "/_api/merlinclash_acl",
			dataFilter: filterAclTabs,
			dataType: "json",
			async: false,
			success: function(data) {
				db_acl = data.result[0];
				refresh_acl_html(db_acl);

			//write dynamic table value
			for (var i = 1; i < acl_node_max + 1; i++) {
				if (typeof db_acl["merlinclash_acl_type_" + i] == "undefined") {
					continue;
				}
				$('#merlinclash_acl_type_' + i).val(db_acl["merlinclash_acl_type_" + i]);
				// $('#merlinclash_acl_content_' + i).val(decodeURIComponent(Base64.decode(db_acl["merlinclash_acl_content_" + i])));
				var decoded = decodeURIComponent(Base64.decode(db_acl["merlinclash_acl_content_" + i]));
				// 去除所有控制字符和不可见字符
				decoded = decoded.replace(/[\x00-\x1F\x7F-\x9F]/g, '');
				$('#merlinclash_acl_content_' + i).val(decoded);
				$('#merlinclash_acl_lianjie_' + i).val(db_acl["merlinclash_acl_lianjie_" + i]);
				// $('#merlinclash_acl_protocol_' + i).val(db_acl["merlinclash_acl_protocol_" + i]);

			}
			//after table generated and value filled, set default value for first line_image1
			// $('#merlinclash_acl_protocol').val("none");
		}
	});
	}
	function addTr() {
		if(!$.trim($('#merlinclash_acl_type').val())){
			mcMessage("类型不能为空！");
			return false;
		}
		if(!$.trim($('#merlinclash_acl_content').val())){
			mcMessage("内容不能为空！");
			return false;
		}
		if(!$.trim($('#merlinclash_acl_lianjie').val())){
			mcMessage("连接方式不能为空！");
			return false;
		}
		var acls = {};
		var p = "merlinclash_acl";
		acl_node_max += 1;
		var params = ["type", "content", "lianjie"];
		for (var i = 0; i < params.length; i++) {
			acls[p + "_" + params[i] + "_" + acl_node_max] = Base64.encode(encodeURIComponent($('#' + p + "_" + params[i]).val()));
		}
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "clash_saveacls.sh", "params":["save"], "fields": acls};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			error: function(xhr) {
				console.log("error in posting config of table");
			},
			success: function(response) {
                if (!reportConfig(response)) mcMessage($("#mcApplyResult").text());
				refresh_acl_table();
				proxygroup_select_get();
				proxytype_select_get();
				// $('#merlinclash_acl_protocol').val("none");
			}
		});
		aclid = 0;
	}
	function delTr(o) {
		var id = $(o).attr("id");
		var ids = id.split("_");
		var p = "merlinclash_acl";
		id = ids[ids.length - 1];
		var acls = {};
		var params = ["type", "content", "lianjie"];
		for (var i = 0; i < params.length; i++) {
			db_merlinclash[p + "_" + params[i] + "_" + id] = acls[p + "_" + params[i] + "_" + id] = "";
		}
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "clash_saveacls.sh", "params":["del"], "fields": acls};

		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response) {
                if (!reportConfig(response)) mcMessage($("#mcApplyResult").text());
				proxygroup_select_get();
				proxytype_select_get();
				refresh_acl_table();

			}
		});
	}
	//-----------------------删除所有自定规则 开始----------------------//
	function delallaclconfigs() {
		mcConfirm('确定删除所有自定义规则吗？', function() {
			getaclconfigsmax();
			if(acl_node_max != "undefined"){
				var p = "merlinclash_acl";
				acl_node_del = acl_node_max;
				var acls = {};
				var params = ["type", "content", "lianjie"];
				for (var j=acl_node_del; j>0; j--) {
					for (var i = 0; i < params.length; i++) {
						db_merlinclash[p + "_" + params[i] + "_" + j] = acls[p + "_" + params[i] + "_" + j] = "";
					}
				}
				acl_node_max = 0;
				var id = parseInt(Math.random() * 100000000);
				var postData = {"id": id, "method": "clash_saveacls.sh", "params":["del"], "fields": acls};

				intoQueue({
					type: "POST",
					cache:false,
					url: "/_api/",
					data: JSON.stringify(postData),
					dataType: "json",
					success: function(response) {
                if (!reportConfig(response)) return mcMessage($("#mcApplyResult").text(), refreshpage);
						refresh_acl_table();
						refreshpage();
					}
				});
			}
			return true;
		});
	}
	function getaclconfigsmax(){
		intoQueue({
			type: "GET",
			url: "/_api/merlinclash_acl",
			dataFilter: filterAclTabs,
			dataType: "json",
			async: false,
			success: function(data) {
				db_acls = data.result[0];
				getACLConfigs();
				//after table generated and value filled, set default value for first line_image1
			}
		});
	}
	//-----------------------删除所有自定规则 结束----------------------//

function refresh_acl_html(db_acl) {
        acl_confs = getACLConfigs(db_acl);
        var n = 0;
        for (var i in acl_confs) {
            n++;
        }
        var code = '';
        code += '<div id="merlinclash_cusrule_table">'
        // acl table th
        code += '<table width="750px" border="0" align="center" cellpadding="4" cellspacing="0" class="FormTable_table acl_lists" style="margin:-1px 0px 0px 0px;">'
        code += '<tr>'
        code += '<th width="20%" style="text-align: center; vertical-align: middle;"><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(2)">类型</a></th>'
        code += '<th width="30%" style="text-align: center; vertical-align: middle;"><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(3)">内容</a></th>'
	    code += '<th width="20%" style="text-align: center; vertical-align: middle;"><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(4)">连接方式</a></th>'
        code += '<th width="8%">操作</th>'
        code += '</tr>'
	    code += '</table>'
        // acl table input area
	    code += '<table id="ACL_table" width="750px" border="0" align="center" cellpadding="4" cellspacing="0" class="list_table acl_lists" style="margin:-1px 0px 0px 0px;">'
	    code += '<tr>'
	    //类型
	    code += '<td width="20%">'
	    code += '<select id="merlinclash_acl_type" style="width:120px;margin:0px 0px 0px 2px;text-align:center;text-align-last:center;padding-left: 12px;" class="input_option">'
	    code += '</select>'
        code += '</td>'
        //内容
        code += '<td width="30%">'
        code += '<input type="text" id="merlinclash_acl_content" class="input_15_table" maxlength="9999" style="width:200px;text-align:center" placeholder="" />'
        code += '</td>'
        //连接
        code += '<td width="20%">'
        code += '<select id="merlinclash_acl_lianjie" style="width:120px;margin:0px 0px 0px 2px;text-align:center;text-align-last:center;padding-left: 12px;" class="input_option">'
        code += '</select>'
        code += '</td>'

        // add/delete 按钮
        code += '<td width="8%">'
        code += '<input style="margin-left: 6px;margin: -2px 0px -4px -2px;" type="button" class="add_btn" onclick="addTr()" value="" />'
        code += '</td>'
        code += '</tr>'
        // acl table rule area
        // 获取所有键并保持原顺序（正序）
        var fields = [];
        for (var field in acl_confs) {
	        fields.push(field);
        }
        // 直接按原顺序遍历（正序）
        for (var i = 0; i < fields.length; i++) {
            var field = fields[i];
            var ac = acl_confs[field];
            code += '<tr id="acl_tr_' + ac["acl_node"] + '">';
            code += '<td width="20%" id="merlinclash_acl_type_' + ac["acl_node"] + '">' + ac["type"] + '</td>';
            code += '<td width="40%">';
            code += '<input type="text" id="merlinclash_acl_content_' + ac["acl_node"] + '" class="input_option_2" maxlength="9999" placeholder="" />';
            code += '</td>';
            code += '<td width="20%" id="merlinclash_acl_lianjie_' + ac["acl_node"] + '">' + ac["lianjie"] + '</td>';
            code += '<td width="10%">';
            code += '<input style="margin: -2px 0px -4px -2px;" id="acl_node_' + ac["acl_node"] + '" class="remove_btn" type="button" onclick="delTr(this);" value="">'
            code += '</td>';
            code += '</tr>';
        }
        code += '</table>';
        code += '</div>'
        $('#merlinclash_acl_table').html(code);
        mcResizeColumns(E("merlinclash_cusrule_table"), "rules",
            ["24%", "44%", "24%", "8%"], [96, 95, 98, 0]);
	}
function getACLConfigs(db_acl) {
    var dict = {};
    for (var field in db_acl) {
        names = field.split("_");
        dict[names[names.length - 1]] = 'ok';
    }
    acl_confs = {};
    var p = "merlinclash_acl";
    var params = ["type", "content", "lianjie"];
    for (var field in dict) {
        var obj = {};
        for (var i = 0; i < params.length; i++) {
            var ofield = p + "_" + params[i] + "_" + field;
            if (typeof db_acl[ofield] == "undefined") {
                obj = null;
                break;
            }
            var value = decodeURIComponent(Base64.decode(db_acl[ofield]));
            // 对 lianjie 字段进行特殊处理，将 + 替换为空格
            if (params[i] === "lianjie") {
                value = value.replace(/\+/g, ' ');
            }
            obj[params[i]] = value;
        }
        if (obj != null) {
            var node_a = parseInt(field);
            if (node_a > acl_node_max) {
                acl_node_max = node_a;
            }
            obj["acl_node"] = field;
            acl_confs[field] = obj;
        }
    }
    return acl_confs;
}
	//----------------------------自定规则代码部分END--------------------------------------//
	//----------------------------访问控制部分BEGIN--------------------------------//
	function getnoKPACLConfigs() {
		var dict = {};
		for (var field in db_nokpacl) {
			names = field.split("_");
			dict[names[names.length - 1]] = 'ok';
		}
		nokpacl_confs = {};
		var p = "merlinclash_nokpacl";
		var params = ["ip", "mac", "port", "mode"];
		for (var field in dict) {
			var obj = {};
			if (typeof db_nokpacl[p + "_name_" + field] == "undefined") {
				obj["name"] = db_nokpacl[p + "_ip_" + field];
			} else {
				obj["name"] = db_nokpacl[p + "_name_" + field];
			}
			for (var i = 0; i < params.length; i++) {
				var ofield = p + "_" + params[i] + "_" + field;
				if (typeof db_nokpacl[ofield] == "undefined") {
					obj = null;
					break;
				}
				obj[params[i]] = db_nokpacl[ofield];
			}
			if (obj != null) {
				var node_a = parseInt(field);
				if (node_a > nokpacl_node_max) {
					nokpacl_node_max = node_a;
				}
				obj["nokpacl_node"] = field;
				nokpacl_confs[field] = obj;
			}
		}
		return nokpacl_confs;
	}
	function markAccessPending() {
		$("#mcApplyResult").text("访问控制已修改，点击「保存并应用」更新运行规则").addClass("mc-warning");
	}
	function addnokpaclTr() {
		if(!$.trim($('#merlinclash_nokpacl_ip').val())){
			mcMessage("主机IP地址不能为空！");
			return false;
		}
		if(!$.trim($('#merlinclash_nokpacl_name').val())){
			mcMessage("主机别名不能为空！");
			return false;
		}
		var nokpacls = {};
		var p = "merlinclash_nokpacl";
		nokpacl_node_max += 1;
		var params = ["ip", "mac", "name", "port", "mode"];
		for (var i = 0; i < params.length; i++) {
			nokpacls[p + "_" + params[i] + "_" + nokpacl_node_max] = $('#' + p + "_" + params[i]).val();
		}
		if(nokpacls["merlinclash_nokpacl_mac_" + nokpacl_node_max] ==""){
			nokpacls["merlinclash_nokpacl_mac_" + nokpacl_node_max] = " "
		}
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "dummy_script.sh", "params":[], "fields": nokpacls};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			error: function(xhr) {
				console.log("error in posting config of table");
			},
			success: function(response) {
				markAccessPending();
				refresh_nokpacl_table();
				E("merlinclash_nokpacl_name").value = ""
				E("merlinclash_nokpacl_ip").value = ""
				E("merlinclash_nokpacl_mac").value = ""
			}
		});
		nokpaclid = 0;
	}
	function delnokpaclTr(o) {
		var id = $(o).attr("id");
		var ids = id.split("_");
		var p = "merlinclash_nokpacl";
		id = ids[ids.length - 1];
		var nokpacls = {};
		var params = ["ip", "mac", "name", "port", "mode"];
		for (var i = 0; i < params.length; i++) {
			db_merlinclash[p + "_" + params[i] + "_" + id] = nokpacls[p + "_" + params[i] + "_" + id] = "";
		}
		var id = parseInt(Math.random() * 100000000);
		var postData = {"id": id, "method": "dummy_script.sh", "params":[], "fields": nokpacls};
		intoQueue({
			type: "POST",
			cache:false,
			url: "/_api/",
			data: JSON.stringify(postData),
			dataType: "json",
			success: function(response) {
				markAccessPending();
				refresh_nokpacl_table();
			}
		});
	}
	function refresh_nokpacl_table(q) {
		intoQueue({
			type: "GET",
			url: "/_api/merlinclash_nokpacl",
			dataType: "json",
			async: false,
			success: function(data) {
				db_nokpacl = data.result[0];
				refresh_nokpacl_html();
				//write default rule port
				//console.log(db_nokpacl["merlinclash_nokpacl_default_port"]);
				if (typeof db_nokpacl["merlinclash_nokpacl_default_port"] != "undefined") {
					$('#merlinclash_nokpacl_default_port').val(db_nokpacl["merlinclash_nokpacl_default_port"]);
				} else {
					//console.log("进来这里");
					$('#merlinclash_nokpacl_default_port').val("all");
				}
				//write dynamic table value
				for (var i = 1; i < nokpacl_node_max + 1; i++) {
					$('#merlinclash_nokpacl_mode_' + i).val(db_nokpacl["merlinclash_nokpacl_mode_" + i]);
					$('#merlinclash_nokpacl_port_' + i).val(db_nokpacl["merlinclash_nokpacl_port_" + i]);
					$('#merlinclash_nokpacl_name_' + i).val(db_nokpacl["merlinclash_nokpacl_name_" + i]);
					$('#merlinclash_nokpacl_mac_' + i).val(db_nokpacl["merlinclash_nokpacl_mac_" + i]);
				}
				if(db_merlinclash["merlinclash_nokpacl_default_mode"]){
					$('#merlinclash_nokpacl_default_mode').val(db_merlinclash["merlinclash_nokpacl_default_mode"]);
				}
				//set default rule port to all when game mode enabled
				set_nodefault_port();
				//after table generated and value filled, set default value for first line_image1
				$('#merlinclash_nokpacl_mode').val("0");
				$('#merlinclash_nokpacl_port').val("all");
				set_nomode_1();
			}
		});
	}
	function set_nomode_1() {
		if ($('#merlinclash_nokpacl_mode').val() == 0) {
			$("#merlinclash_nokpacl_port").val("all");
			E("merlinclash_nokpacl_port").disabled = true;
			E("merlinclash_nokpacl_port").title = "不可更改，不走代理下默认全端口";
		} else if ($('#merlinclash_nokpacl_mode').val() == 1) {
			$("#merlinclash_nokpacl_port").val("80,443");
			E("merlinclash_nokpacl_port").disabled = false;
			E("merlinclash_nokpacl_port").title = "";
		}
	}
	function set_nomode_2(o) {
		var id2 = $(o).attr("id");
		var ids2 = id2.split("_");
		id2 = ids2[ids2.length - 1];
		if ($(o).val() == 0) {
			$("#merlinclash_nokpacl_port_" + id2).val("all");
			E("merlinclash_nokpacl_port_" + id2).readOnly = "readonly";
		} else if ($(o).val() == 1) {
			$("#merlinclash_nokpacl_port_" + id2).val("all");
			E("merlinclash_nokpacl_port_" + id2).readOnly = "";
		} else if ($(o).val() == 2) {
			$("#merlinclash_nokpacl_port_" + id2).val("22,80,443");
		}
	}
	function set_nodefault_port() {
		//console.log($('#merlinclash_nokpacl_default_mode').val());
		if ($('#merlinclash_nokpacl_default_mode').val() == 0) {
			$("#merlinclash_nokpacl_default_port").val("all");
			E("merlinclash_nokpacl_default_port").readOnly = "readonly";
			E("merlinclash_nokpacl_default_port").title = "不可更改，不走代理下默认全端口";
		} else {

			//$("#merlinclash_nokpacl_default_port").val("all");
			//console.log(db_merlinclash["merlinclash_nokpacl_default_port"]);
			if(db_merlinclash["merlinclash_nokpacl_default_port"]){
				$("#merlinclash_nokpacl_default_port").val(db_merlinclash["merlinclash_nokpacl_default_port"]);
			}else{
				$("#merlinclash_nokpacl_default_port").val("all");
			}

			E("merlinclash_nokpacl_default_port").readOnly = "";
			E("merlinclash_nokpacl_default_port").title = "";
		}
	}
	function refresh_nokpacl_html() {
		nokpacl_confs = getnoKPACLConfigs();
		var n = 0;
		for (var i in nokpacl_confs) {
			n++;
		}
		var code = '';
		// acl table th
		code += '<table width="750px" border="0" align="center" cellpadding="4" cellspacing="0" class="FormTable_table nokpacl_lists" style="margin:-1px 0px 0px 0px;">'
		code += '<tr>'
		code += '<th width="20%">主机IP地址</th>'
		code += '<th width="20%">主机MAC地址</th>'
		code += '<th width="22%">主机别名</th>'
		code += '<th width="15%">访问控制</th>'
		code += '<th width="15%">目标端口</th>'
		code += '<th width="8%">操作</th>'
		code += '</tr>'
		code += '</table>'
		// acl table input area
		code += '<table id="noKPACL_table" width="750px" border="0" align="center" cellpadding="4" cellspacing="0" class="list_table nokpacl_lists" style="margin:-1px 0px 0px 0px;">'
		code += '<tr>'
		// ip addr merlinclash_nokpacl_ip 主机IP地址
		code += '<td width="20%">'
		code += '<input type="text" maxlength="18" class="input_15_table" id="merlinclash_nokpacl_ip" align="left" style="float:left;width:110px;margin-left:0px;text-align:center" autocomplete="off" onClick="hidenokpClients_Block();" autocorrect="off" autocapitalize="off">'
		code += '<img id="pull_arrow" width="14" height="14" src="images/arrow-down.gif" align="right" onclick="pullnokpLANIPList(this);" title="<#select_IP#>">'
		code += '<div id="nokpClientList_Block" class="clientlist_dropdown" style="margin-left:2px;margin-top:25px;"></div>'
		code += '</td>'
		// name merlinclash_nokpacl_mac 主机MAC地址
		code += '<td width="20%">'
		code += '<input type="text" id="merlinclash_nokpacl_mac" class="input_15_table" maxlength="50" style="width:133px;text-align:center" placeholder="" />'
		code += '</td>'
		// name merlinclash_kpacl_name 主机别名
		code += '<td width="22%">'
		code += '<input type="text" id="merlinclash_nokpacl_name" class="input_15_table" maxlength="50" style="width:133px;text-align:center" placeholder="" />'
		code += '</td>'
		// mode merlinclash_kpacl_mode 访问控制
		code += '<td width="15%">'
		code += '<select id="merlinclash_nokpacl_mode" style="width:100px;margin:0px 0px 0px 2px;text-align:center;text-align-last:center;padding-left: 0px;" class="input_option" onchange="set_nomode_1(this);">'
		code += '<option value="0">不通过代理</option>'
		code += '<option value="1">通过clash</option>'
		code += '</select>'
		code += '</td>'
		// port merlinclash_kpacl_port 目标端口
		code += '<td width="15%">'
		code += '<select id="merlinclash_nokpacl_port" style="width:100px;margin:0px 0px 0px 2px;text-align-last:center;padding-left: 0px;" class="input_option">'
		code += '<option value="all">all</option>'
		code += '<option value="80,443">80,443</option>'
		code += '<option value="22,80,443">22,80,443</option>'
		code += '</select>'
		code += '</td>'
		// add/delete 按钮
		code += '<td width="8%">'
		code += '<input style="margin-left: 6px;margin: -2px 0px -4px -2px;" type="button" class="add_btn" onclick="addnokpaclTr()" value="" />'
		code += '</td>'
		code += '</tr>'
		// acl table rule area
		for (var field in nokpacl_confs) {
			var nokp = nokpacl_confs[field];
			code += '<tr id="nokpacl_tr_' + nokp["nokpacl_node"] + '">';
			// ip merlinclash_nokpacl_ip 主机IP地址
			code += '<td width="20%">' + nokp["ip"] + '</td>';
			//merlinclash_nokpacl_mac 主机MAC地址
			code += '<td width="20%">';
			code += '<input type="text" placeholder="' + nokp["nokpacl_node"] + '号机" id="merlinclash_nokpacl_mac_' + nokp["nokpacl_node"] + '" name="merlinclash_nokpacl_mac_' + nokp["nokpacl_node"] + '" class="input_option_2" maxlength="50" style="width:133px;" placeholder="" />';
			code += '</td>';
			//merlinclash_nokpacl_name 主机别名
			code += '<td width="22%">';
			code += '<input type="text" placeholder="' + nokp["nokpacl_node"] + '号机" id="merlinclash_nokpacl_name_' + nokp["nokpacl_node"] + '" name="merlinclash_nokpacl_name_' + nokp["nokpacl_node"] + '" class="input_option_2" maxlength="50" style="width:133px;" placeholder="" />';
			code += '</td>';
			//merlinclash_nokpacl_mode 访问控制
			code += '<td width="15%">';
			code += '<select id="merlinclash_nokpacl_mode_' + nokp["nokpacl_node"] + '" name="merlinclash_nokpacl_mode_' + nokp["nokpacl_node"] + '" style="width:100px;margin:0px 0px 0px 2px;" class="sel_option" onchange="set_nomode_2(this);">';
			code += '<option value="0">不通过代理</option>';
			code += '<option value="1">通过clash</option>';
			code += '</select>'
			code += '</td>';
			//merlinclash_nokpacl_port 目标端口
			code += '<td width="15%">';
			if (nokp["mode"] == 0) {
				code += '<input type="text" id="merlinclash_nokpacl_port_' + nokp["nokpacl_node"] + '" name="merlinclash_nokpacl_port_' + nokp["nokpacl_node"] + '" class="input_option_2" maxlength="50" style="width:100px;" title="不可更改，不通过clash下默认全端口" readonly = "readonly" />';
			} else {
				code += '<input type="text" id="merlinclash_nokpacl_port_' + nokp["nokpacl_node"] + '" name="merlinclash_nokpacl_port_' + nokp["nokpacl_node"] + '" class="input_option_2" maxlength="50" style="width:100px;" placeholder="" />';
			}
			code += '</td>';
			//按钮
			code += '<td width="8%">';
			code += '<input style="margin: -2px 0px -4px -2px;" id="nokpacl_node_' + nokp["nokpacl_node"] + '" class="remove_btn" type="button" onclick="delnokpaclTr(this);" value="">'
			code += '</td>';
			code += '</tr>';
		}
		//底行
		code += '<tr>';
		//所有主机
		if (n == 0) {
			code += '<td width="20%">所有主机</td>';
		} else {
			code += '<td width="20%">其它主机</td>';
		}
		//默认规则
		code += '<td width="20%">默认规则</td>';
		//默认规则
		if (n == 0) {
			code += '<td width="20%">所有主机</td>';
		} else {
			code += '<td width="20%">其它主机</td>';
		}
		//访问控制

		code += '<td width="15%">';
		code += '<select id="merlinclash_nokpacl_default_mode" style="width:100px;margin:0px 0px 0px 2px;" class="sel_option" onchange="set_nodefault_port();">';
		code += '<option value="0">不通过代理</option>';
		code += '<option value="1" selected>通过clash</option>';
		code += '</select>';
		code += '</td>';

		//默认端口
		code += '<td width="15%">';
		code += '<input type="text" id="merlinclash_nokpacl_default_port" class="input_option_2" maxlength="50" style="width:100px;" placeholder="" />';
		code += '</td>';
		//按钮为空
		code += '<td width="8%">';
		code += '</td>';
		code += '</tr>';
		code += '</table>';

		$('#merlinclash_nokpacl_table').html(code);
		mcResizeColumns(E("merlinclash_nokpacl_table"), "access",
			["20%", "20%", "22%", "15%", "15%", "8%"], [115, 90, 80, 90, 72, 0]);

		showDropdownClientList('setnokpClientIP', 'ip>mac>name', 'all', 'nokpClientList_Block', 'pull_arrow', 'online');
	}
	function setnokpClientIP(ip, mac, name) {
		E("merlinclash_nokpacl_ip").value = ip;
		E("merlinclash_nokpacl_mac").value = mac;
		E("merlinclash_nokpacl_name").value = name;
		hidenokpClients_Block();
	}
	function pullnokpLANIPList(obj) {
		var element = E('nokpClientList_Block');
		var isMenuopen = element.offsetWidth > 0 || element.offsetHeight > 0;
		if (isMenuopen == 0) {
			obj.src = "/images/arrow-top.gif"
			element.style.display = 'block';
		} else{
			hidenokpClients_Block();
		}
	}
	function hidenokpClients_Block() {
		E("pull_arrow").src = "/images/arrow-down.gif";
		E('nokpClientList_Block').style.display = 'none';
	}
	//----------------------------访问控制部分END----------------------------------//

	var merlinclash = {
		checkIP: () => {
		},
	}

</script>
</head>
<body id="app" skin='<% nvram_get("sc_skin"); %>' onload="init();">
	<template id="mcDismissTemplate">
		<button type="button" class="mcDismiss" aria-label="关闭弹窗" title="关闭">
			<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false">
				<path d="M6.5 6.5 17.5 17.5 M17.5 6.5 6.5 17.5"/>
			</svg>
		</button>
	</template>
	<template id="mcMessageTemplate">
		<dialog class="mcDialog mcMessage" aria-labelledby="mcMessageTitle">
			<h2 id="mcMessageTitle"></h2>
			<div class="mcBody"><p></p></div>
			<form method="dialog" class="mcActionsBar">
				<input class="button_gen" type="submit" value="取消" autofocus>
				<input class="button_gen" type="submit" value="确定">
			</form>
		</dialog>
	</template>
	<dialog class="mcDialog" id="mcSourceDialog" aria-labelledby="mcSourceTitle" oncancel="event.preventDefault(); MCEditor.close()">
		<h2 id="mcSourceTitle"></h2>
		<div class="mcBody">
			<label id="mcSectionBar" hidden>编辑范围　<select id="mcSection" class="input_option" aria-label="编辑范围"></select></label>
			<p id="mcNodeHint" hidden>按 YAML 格式填写节点，可用 groups 指定要加入的已有策略组</p>
			<textarea id="mcSourceEditor" spellcheck="false" autocapitalize="off" autocomplete="off" wrap="off" aria-label="YAML 内容" hidden></textarea>
			<label id="mcRulesOption" hidden><input id="mcUseRules" type="checkbox"> 在本地规则前加入插件自定义规则</label>
			<p id="mcSourceNotice" role="status"></p>
		</div>
		<div class="mcActionsBar">
			<input class="button_gen" type="button" data-mc-close id="mcSourceClose" onclick="MCEditor.close()" value="关闭">
			<input class="button_gen" type="button" id="mcSourceRetry" value="重新读取" hidden>
			<input class="button_gen" type="button" id="mcSourceSave" onclick="MCEditor.save()" value="校验并保存" hidden>
		</div>
	</dialog>
	<dialog class="mcDialog" id="common_text_editor" aria-labelledby="mcTemplateTitle" oncancel="event.preventDefault(); common_text_editor_close()">
		<h2 id="mcTemplateTitle">编辑<span id="common_text_editor_title"></span></h2>
		<div class="mcBody">
			<p id="common_text_editor_content"></p>
			<textarea id="common_text_editor_text" wrap="off" autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false" aria-labelledby="mcTemplateTitle" hidden></textarea>
			<p id="mcTemplateNotice" role="status"></p>
		</div>
		<div class="mcActionsBar">
			<input class="button_gen" data-mc-close id="edit_node" type="button" onclick="common_text_editor_close()" value="关闭">
			<input class="button_gen" id="mcTemplateRetry" type="button" value="重新读取" hidden>
			<input class="button_gen" id="common_text_editor_save" type="button" value="保存设置" hidden>
		</div>
	</dialog>
	<dialog class="mcDialog mcMonitor" id="detail_status" aria-labelledby="mcDiagnosticTitle">
		<h2 id="mcDiagnosticTitle"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12h5l3-9 4 18 3-9h5"/></svg>网络诊断</h2>
		<div class="mcBody">
			<div id="mcCheckBar" class="mcTools" hidden>
				<span id="mcCheckCount" role="status"></span>
				<input type="button" class="mcTool" id="mcRaw" onclick="MCTraffic.report()" value="完整报告">
			</div>
			<div id="mcResources" hidden></div>
			<div id="mcChecks" hidden></div>
			<textarea wrap="off" id="proc_status" readonly aria-label="网络诊断结果" spellcheck="false"></textarea>
			<p class="mcCaption">原始报告含网络地址，分享时建议使用脱敏诊断包并核对内容</p>
		</div>
		<div class="mcActionsBar">
			<input class="button_gen" type="button" data-mc-close onclick="close_proc_status()" value="关闭">
			<input class="button_gen" type="button" onclick="MCTraffic.probe()" value="连通性测试">
			<input class="button_gen" type="button" onclick="get_proc_status()" value="刷新诊断">
			<a id="mcDiagnosticFile" href="/_temp/clash_proc_status.txt" download="MerlinClash-diagnostics.txt" hidden></a>
			<input class="button_gen" type="button" id="mcDownload" onclick="E('mcDiagnosticFile').click()" value="下载诊断">
			<input class="button_gen" type="button" id="mcBundle" onclick="MCEditor.diagnostics()" value="脱敏诊断包" title="含脱敏网络报告、启动及内核日志摘要、配置概况">
			<input class="button_gen mcPrimary" type="button" onclick="MCTraffic.open()" value="实时连接">
		</div>
	</dialog>
	<dialog class="mcDialog mcMonitor" id="mcProbe" aria-labelledby="mcProbeTitle">
		<h2 id="mcProbeTitle"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12h5l3-9 4 18 3-9h5"/></svg>连通性测试</h2>
		<div class="mcBody">
			<div id="mcProbeRows" hidden></div>
			<p id="mcProbeStatus" class="mcCaption" role="status"></p>
		</div>
		<div class="mcActionsBar">
			<input class="button_gen" type="button" data-mc-close onclick="this.closest('dialog').close()" value="关闭">
			<input class="button_gen mcPrimary" id="mcProbeRun" type="button" disabled value="开始测试">
		</div>
	</dialog>
	<dialog class="mcDialog mcMonitor" id="mcTraffic" aria-labelledby="mcTrafficTitle" onclose="MCTraffic.stop()">
		<h2 id="mcTrafficTitle"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 7h17l-4-4m5 14H4l4 4"/></svg>实时连接</h2>
		<div class="mcBody">
			<div class="mcTools">
				<label class="mcSearch"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="M16 16l5 5"/></svg>
					<input type="search" id="mcFilter" autofocus placeholder="设备名称、IP、域名、规则或出口" aria-label="筛选连接" maxlength="64" oninput="MCTraffic.search()">
				</label>
				<label id="mcOnlyLabel" title="拒绝、失败，或已上传但建立 30 秒后仍无下载的 TCP 连接"><input id="mcOnlyIssues" type="checkbox" onchange="MCTraffic.search()">仅异常</label>
				<select id="mcInterval" aria-label="实时连接刷新间隔" title="刷新间隔" onchange="MCTraffic.intervalChanged()">
					<option value="1">每 1 秒</option>
					<option value="2">每 2 秒</option>
					<option value="3" selected>每 3 秒</option>
					<option value="5">每 5 秒</option>
					<option value="10">每 10 秒</option>
					<option value="30">每 30 秒</option>
				</select>
				<input class="mcTool" type="button" id="mcPause" onclick="MCTraffic.pause()" value="暂停刷新">
				<span id="mcTotals"></span>
			</div>
			<div class="mcTools" id="mcOverride" hidden>
				<span id="mcRouteInfo"></span>
				<input class="mcTool" type="button" id="mcRestore" value="恢复原规则" onclick="MCTraffic.restore()">
			</div>
			<div class="mcList">
				<table aria-label="Mihomo 活动连接">
					<thead><tr>
						<th><input type="checkbox" id="mcSelectAll" aria-label="全选筛选结果" onchange="MCTraffic.selectAll(this.checked)"></th>
						<th>来源设备</th><th>协议</th><th>访问目标</th><th>出口</th><th>命中规则</th><th>上传</th><th>下载</th>
					</tr></thead>
					<tbody id="mcConnections"></tbody>
				</table>
			</div>
			<div class="mcTools mcListInfo">
				<p id="mcTrafficNotice" role="status"></p>
				<span id="mcRange"></span>
			</div>
			<div class="mcTools" id="mcRoutePicker" hidden>
				<select id="mcRouteGroup" aria-label="临时出口策略组"></select>
				<input class="button_gen mcPrimary" type="button" id="mcApplyRoute" value="确认出口" onclick="MCTraffic.apply()">
			</div>
		</div>
		<div class="mcActionsBar">
			<input class="button_gen" type="button" data-mc-close onclick="document.getElementById('mcTraffic').close()" value="关闭">
			<input class="button_gen mcPrimary" type="button" id="mcRoute" value="临时出口" onclick="MCTraffic.choose()" disabled>
			<input class="button_gen" type="button" id="mcDisconnect" value="断开所选连接" onclick="MCTraffic.disconnect()" disabled>
		</div>
	</dialog>
    <div id="TopBanner"></div>
	<div id="Loading" class="popup_bg"></div>
	<input type="button" class="button_gen" id="mcLogResume" hidden value="查看任务日志" onclick="resumeMCLog()">
	<div id="LoadingBar" class="popup_bar_bg_ks" style="z-index: 10000;" >
		<table cellpadding="5" cellspacing="0" id="loadingBarBlock" class="loadingBarBlock" align="center">
			<tr>
				<td height="100">
					<div id="loading_block3" style="margin:10px 56px 10px 10px;min-height:32px;line-height:32px;font-size:12pt;"></div>
					<div id="loading_block2" style="margin:10px auto;width:95%;"></div>
					<div id="log_content2" style="margin-left:15px;margin-right:15px;margin-top:10px;overflow:hidden">
						<textarea cols="50" rows="30" wrap="off" readonly="readonly" id="log_content3" autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false" style="border:1px solid #000;width:99%; font-family:'Lucida Console'; font-size:11px;background:transparent;color:#FFFFFF;outline: none;padding-left:3px;padding-right:22px;overflow-x:hidden"></textarea>
					</div>
					<div id="ok_button" class="apply_gen" style="background: #000;display: none;">
						<input id="ok_button1" class="button_gen" type="button" onclick="hideMCLoadingBar()" value="确定">
					</div>
				</td>
			</tr>
		</table>
	</div>
	<table class="content" align="center" cellpadding="0" cellspacing="0">
		<tr>
			<td width="17">&nbsp;</td>
			<td valign="top" width="202">
				<div id="mainMenu"></div>
				<div id="subMenu"></div>
			</td>
			<td valign="top">
				<div id="tabMenu" class="submenuBlock"></div>
				<table width="98%" border="0" align="left" cellpadding="0" cellspacing="0" style="display: block;">
					<tr>
						<td align="left" valign="top">
							<div>
								<table width="760px" border="0" cellpadding="5" cellspacing="0" bordercolor="#6b8fa3" class="FormTitle" id="FormTitle">
									<tr>
										<td bgcolor="#4D595D" colspan="3" valign="top">
											<div>&nbsp;</div>
											<div class="formfonttitle">Magic Catling 2</div>
											<div style="float:right; width:15px; height:25px;margin-top:-20px">
												<img id="return_btn" onclick="reload_Soft_Center();" align="right" style="cursor:pointer;position:absolute;margin-left:-30px;margin-top:-25px;" title="返回软件中心" src="/images/backprev.png" onMouseOver="this.src='/images/backprevclick.png'" onMouseOut="this.src='/images/backprev.png'"></img>
											</div>
											<div style="margin:10px 0 10px 5px;" class="splitLine"></div>
											<div class="SimpleNote" id="head_illustrate">
												<p>Magic Catling2是一个基于<a href='https://github.com/MetaCubeX/mihomo' target='_blank'><em><u>Mihomo内核</u></em></a>的代理程序，支持<em>SS</em>、<em>SSR</em>、<em>Vmess</em>、<em>Vless</em>、<em>Trojan</em>、<em>Hysteria</em>等协议科学上网。</p>
											</div>
											<div id="merlinclash_switch_show" style="margin:-1px 0px 0px 0px;">
												<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" id="merlinclash_switch_table">
													<thead>
														<tr>
															<td colspan="2">状态</td>
														</tr>
													</thead>
													<tr>
														<th class="sp_bottom_line" id="merlinclash_switch">总开关</th>
														<td class="sp_bottom_line" colspan="2">
															<div class="switch_field" style="display:table-cell;float: left;">
																<label for="merlinclash_enable">
																	<input id="merlinclash_enable" onclick="apply()" class="switch" type="checkbox" style="display: none;">
																	<div class="switch_container" >
																		<div class="switch_bar"></div>
																		<div class="switch_circle transition_style">
																			<div></div>
																		</div>
																	</div>
																</label>
															</div>
															<div id="merlinclash_version_show" style="display:table-cell;float: left;position: absolute;margin-left:70px;padding: 5.5px 0px;">
																<a class="hintstyle">
																	<i>当前版本：</i>
																</a>
															</div>
															<div class="mcMainActions">
																<a class="ks_btn" role="button" id="mcSmartApply" href="javascript:void(0);" onclick="apply(true)" title="保存页面设置并校验当前配置，没有网络改动时直接热重载，需重启时会提示">保存并应用</a>
																<a class="ks_btn" role="button" id="merlinclash_restart" onclick="apply()" href="javascript:void(0);">重启&保存</a>
																<a class="ks_btn" role="button" onclick="get_proc_status()" href="javascript:void(0);">详细状态</a>
															</div>
														</td>
													</tr>
													<tr id="clash_state">
														<th class="sp_bottom_line">运行状态</th>
														<td class="sp_bottom_line">
															<div style="display:table-cell;float: left;margin-left:0px;">
																<div id="merlinclash_core_version">
																	<span id="core_state1">clash：</span>
																</div>
																<span id="clash_state1">内核启动时间 - Waiting...</span>
																<br/>
																<span id="clash_state2">内核进程状态 - Waiting...</span>
																<br/>
																<span id="clash_state3">实时守护进程 - Waiting...</span>
															</div>
														</td>
													</tr>
													<tr id="ip_state">
														<th>连通检查</th>
														<td>
															<div style="padding-right: 20px;">
																<div style="display: flex;">
																	<div style="width: 61.8%">IP 地址检查</div>
																	<div style="width: 20%">网站访问检查</div>
																</div>
															</div>
															<div>
																<div style="display: flex;">
																	<div style="width: 61.8%">
																		<p><span class="ip-title">国内</span>:&nbsp;<span id="ip-ipipnet">Waiting....</span></p>
																		<p><span class="ip-title">海外</span>:&nbsp;<span id="ip-ipapi">Waiting....</span>&nbsp;<span id="ip-ipapi-geo"></span></p>
																	</div>
																	<div style="width: 40%">

																		<p><span class="ip-title">国内</span>&nbsp;:&nbsp;<span id="http-baidu">Waiting....</span></p>
																		<p><span class="ip-title">海外</span>&nbsp;:&nbsp;<span id="http-google">Waiting....</span></p>
																	</div>
																</div>
															</div>
														</td>
													</tr>
												</table>
											</div>

											<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
												<thead>
													<tr>
														<td colspan="2">控制</td>
													</tr>
												</thead>
												<tr id="yamlselect">
													<th>配置文件选择</th>
													<td colspan="2">
														<select id="merlinclash_set_yamlsel_start"  name="yamlsel" dataType="Notnull" msg="配置文件不能为空!" class="input_option" onchange="yaml_sel_change(this)" ></select>
														<span id="mcProfileMode"></span>
														<div id="mcApplyResult" role="status" aria-live="polite"></div>
													</td>
												</tr>

												<tr>
													<th>访问管理面板</th>
													<td colspan="2">
														<div class="merlinclash-btn-container" style="margin-top: 10px">
															<span id="zash"></span>
														<a class="ks_btn" role="button" href="javascript:void(0);" onclick="MCTraffic.open()">实时连接</a>
															<p style="margin-top: 8px">只有在内核正常运行时才可以访问 管理面板</p>
														</div>
													</td>
												</tr>
											</table>
											<div id="tablets">
												<table style="margin:10px 0px 0px 0px;border-collapse:collapse" width="100%" height="37px">
													<tr>
														<td cellpadding="0" cellspacing="0" style="padding:0" border="1" bordercolor="#222">
															<input id="show_btn1" class="show-btn1" style="cursor:pointer" type="button" value="订阅管理" />
															<input id="show_btn0" class="show-btn0" style="cursor:pointer" type="button" value="DNS设置" />
															<input id="show_btn2" class="show-btn2" style="cursor:pointer" type="button" value="自定规则" />
															<input id="show_btn9" class="show-btn9" style="cursor:pointer" type="button" value="访问控制" />
															<input id="show_btn3" class="show-btn3" style="cursor:pointer" type="button" value="高级设置" />
															<input id="show_btn4" class="show-btn4" style="cursor:pointer" type="button" value="附加功能" />
															<input id="show_btn7" class="show-btn7" style="cursor:pointer" type="button" value="日志记录" />
															<input id="show_btn6" class="show-btn6" style="cursor:pointer" type="button" value="当前配置" />
														</td>
													</tr>
												</table>
											</div>
											<!--首页功能区-->
											<div id="tablet_0" style="display: none;">
												<div id="merlinclash-dns" style="margin:-1px 0px 0px 0px;">
													<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
														<thead>
															<tr>
																<td colspan="2">DNS方案</td>
															</tr>
														</thead>
														<tr id="dns_coverage" >
															<th class="sp_bottom_line"><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(10)">DNS覆写</a></th>
															<td class="sp_bottom_line" colspan="2">
																<label for="merlinclash_dns_coverage_sw">
																	<input id="merlinclash_dns_coverage_sw" type="checkbox" name="dnscoverage" class="switch" style="display: none;" onchange="dns_coverage()">
																	<div class="switch_container">
																		<div class="switch_bar"></div>
																		<div class="switch_circle transition_style">
																			<div></div>
																		</div>
																	</div>
																</td>
															</tr>
														</tr>
														<tr id="dns_plan">
															<th class="sp_bottom_line"><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(1)">DNS方案</a></th>
															<td class="sp_bottom_line" colspan="2">
																<p style="color:#FC0">&nbsp;</p>
																<label>
																	<input id="merlinclash_dns_type" type="radio" name="dnsplan" value="rh" checked="checked" onclick="dnsplan_change('rh')">Redir-Host&nbsp;&nbsp;&nbsp;&nbsp;
																</label>
																<label>
																	<input id="merlinclash_dns_type" type="radio" name="dnsplan" value="fi" onclick="dnsplan_change('fi')">Fake-ip&nbsp;&nbsp;&nbsp;&nbsp;
																</label>
																<p style="color:#FC0">&nbsp;</p>
															</td>
														</tr>
														<tr id="dns_fakeipblack">
															<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(28)">黑名单设备解析服务器</a></th>
															<td colspan="2">
																<div class="SimpleNote" id="head_illustrate">
																	<input id="merlinclash_dns_fakeip_server" class="input_15_table" value="223.5.5.5">
																</div>
															</td>
														</tr>
														<tr id="dns_custom">
															<th>自定义DNS</th>
															<td colspan="2">
																<a type="button" id="merlinclash_clash_routerrules_open" class="ks_btn" style="margin-top: 8px;margin-right: 20px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('dns_rh','Redir-Host');" >编辑Redir-Host</a>
																<a type="button" id="merlinclash_clash_routerrules_open" class="ks_btn" style="margin-top: 8px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('dns_fi','Fake-ip');" >编辑Fake-IP</a>
															</td>
														</tr>
													</table>
												</div>
												<div id="merlinclash-dns" style="margin:-1px 0px 0px 0px;">
													<table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
														<thead>
															<tr>
																<td colspan="2">其他设置</td>
															</tr>
														</thead>
														<tr id="dns_hijack">
															<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(12)">DNS劫持</a></th>
															<td colspan="2">
																<label for="merlinclash_dns_dnshijack_sw">
																	<input id="merlinclash_dns_dnshijack_sw" type="checkbox" name="dnshijack" class="switch" style="display: none;">
																	<div class="switch_container" >
																		<div class="switch_bar"></div>
																		<div class="switch_circle transition_style">
																			<div></div>
																		</div>
																	</div>
																</td>
															</tr>
															<tr id="dns_inclash">
																<th>路由自身DNS使用Clash设定</th>
																<td colspan="2">
																	<div class="switch_field" style="display:table-cell;float: left;">
																		<label for="merlinclash_dns_proxydns_sw">
																			<input id="merlinclash_dns_proxydns_sw" type="checkbox" name="cir" class="switch" style="display: none;">
																			<div class="switch_container" >
																				<div class="switch_bar"></div>
																				<div class="switch_circle transition_style">
																					<div></div>
																				</div>
																			</div>
																		</label>
																	</div>
																</td>
															</tr>
															<tr id="dns_clear">
																<th class="sp_bottom_line">清除路由自定义DNS</th>
																<td class="sp_bottom_line" colspan="2">
																	<div class="switch_field" style="display:table-cell;float: left;">
																		<label for="merlinclash_dns_cleardns_sw">
																			<input id="merlinclash_dns_cleardns_sw" type="checkbox" name="dnsclear" class="switch" style="display: none;">
																			<div class="switch_container" >
																				<div class="switch_bar"></div>
																				<div class="switch_circle transition_style">
																					<div></div>
																				</div>
																			</div>
																		</label>
																	</div>
																</td>
															</tr>
															<tr id="ena_sniffer">
																<th>Sniffer域名嗅探</th>
																<td colspan="2">
																	<div class="switch_field" style="display:table-cell;float: left;">
																		<label for="merlinclash_dns_sniffer_sw">
																			<input id="merlinclash_dns_sniffer_sw" type="checkbox" name="sniffer" class="switch" style="display: none;">
																			<div class="switch_container" >
																				<div class="switch_bar"></div>
																				<div class="switch_circle transition_style">
																					<div></div>
																				</div>
																			</div>
																		</label>
																	</div>
																	<input type="button" id="merlinclash_clash_routerrules_open" class="ks_btn" style="margin-bottom: -8px; margin-left: 20px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('sniffer','Sniffer域名嗅探');" value="内容编辑" />
																</td>
															</tr>
															<tr>
																<th>自定义Hosts</th>
																<td colspan="2">
																	<a type="button" id="merlinclash_clash_routerrules_open" class="ks_btn" style="margin-bottom: 8px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('hosts','Hosts');" >编辑Hosts</a>
																</td>
															</tr>

														</table>
													</div>
												</div>

												<!--配置文件-->
												<div id="tablet_1" style="display: none;">
													<div style="margin:-1px 0px 0px 0px;" >
														<table  id="clashimport" style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
															<thead>
																<tr>
																	<td colspan="2">配置导入</td>
																</tr>
															</thead>
															<tr>
																<th class="sp_bottom_line">配置上传<em class="mcImportNote">本地 YAML · 原文保留</em></th>
																<td class="sp_bottom_line">
																	<div class="mcImport">
																		<input type="file" id="clashconfig" name="file" accept=".yaml,.yml" aria-label="选择本地 YAML 文件">
																		<span id="clashconfig_info" style="display:none;">完成</span>
																		<a role="button" href="javascript:void(0);" id="clashconfig-btn-upload" class="ks_btn" onclick="upload_clashconfig()">上传配置文件</a>
																		<a role="button" href="javascript:void(0);" id="mcToggleSubscription" class="ks_btn" aria-controls="subscribe" aria-expanded="false" onclick="toggleSubscription(this)">在线订阅</a>
																	</div>
																</td>
															</tr>
															<tr id="subscribe" hidden>
																<th>
																	<p><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(6)">配置订阅</a></p>
																	<em style="color: gold;">使用订阅原始规则</em>
																</th>
																<td>
																	<div class="mcSubForm">
																		<textarea id="merlinclash_sub_links" aria-label="订阅地址" placeholder="填写一个 Clash YAML 订阅地址（HTTP 或 HTTPS）" spellcheck="false" autocomplete="off"></textarea>
																		<label><span>订阅 UA</span><input id="merlinclash_sub_useragent" class="input_25_table"></label>
																		<label><span>定时更新</span>
																			<select id="merlinclash_sub_updatecycle" class="input_option">
																				<option value="0">不更新</option>
																				<option value="86400">每天</option>
																				<option value="259200" selected>三天</option>
																				<option value="604800">一周</option>
																			</select>
																		</label>
																		<label><span>订阅名称</span>
																			<input id="merlinclash_sub_rename" maxlength="20" class="input_25_table" placeholder="1 至 20 位字母或数字">
																			<a class="ks_btn" role="button" onclick="get_online_yaml3('subscribe')" href="javascript:void(0);">开始订阅</a>
																		</label>
																	</div>
																</td>
															</tr>
														</table>

														<table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
															<thead>
																<tr>
																	<td colspan="2">订阅设置</td>
																</tr>
															</thead>
																<tr id="delyamlselect">
																	<th class="sp_bottom_line">配置管理&nbsp;&nbsp;<span id="clash_yamlsel">当前配置为：</span></th>
																	<td class="sp_bottom_line" colspan="2">
																		<div class="SimpleNote" style="display:table-cell;float: left; height: 110px; line-height: 110px; margin:-40px 0;">
																			<select id="merlinclash_set_yamlsel_edit"  name="delyamlsel" dataType="Notnull" msg="配置文件不能为空!" class="input_option" onchange="del_yaml_sel_change(this)" ></select>
																				<a type="button" style="vertical-align: middle; cursor:pointer;" class="ks_btn" onclick="MCEditor.download('source')" href="javascript:void(0);">下载源文件</a>
																				<a type="button" style="vertical-align: middle; cursor:pointer;" class="ks_btn mcPadded" onclick="del_yaml_sel(0)" href="javascript:void(0);" >删除配置</a>
																				<a id="udpate_yaml_btn" type="button" style="vertical-align: middle; display: none; cursor:pointer;" class="ks_btn mcPadded" onclick="update_yaml_sel(0)" href="javascript:void(0);" >更新配置</a>
																		</div>
																	</td>
																</tr>
																<tr id="mcProfileActions">
																	<th>配置编辑</th>
																	<td colspan="2">
																		<div class="SimpleNote">
																			<a type="button" class="ks_btn" role="button" href="javascript:void(0);" onclick="MCEditor.open('source')">编辑 YAML</a>
																			<a type="button" class="ks_btn" role="button" href="javascript:void(0);" onclick="MCEditor.open('nodes')">独立节点</a>
																			<a type="button" class="ks_btn" role="button" href="javascript:void(0);" onclick="MCEditor.download('runtime')">下载运行副本</a>
																		</div>
																	</td>
																</tr>
																<tr>
																	<th>基础配置</th>
																	<td colspan="2">
																		<a type="button" href="javascript:void(0);" class="ks_btn" style="margin-top: 8px;margin-left: 10px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('head','基础配置');" >编辑基础配置</a>
																	</td>
																</tr>
														</table>

													</div>
												</div>
																<!--日志记录-->
																<div id="tablet_7" style="display: none;">
																	<div id="merlinclash-OPLOG" style="margin:-1px 0px 0px 0px;">
																		<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
																			<thead>
																				<tr>
																					<td colspan="2"><em style="color: gold;">操作日志</em></td>
																				</tr>
																			</thead>
																		</table>
																		<div id="log_content" class="mc_outline" style=" height: 550px;">
																			<textarea class="sbar" cols="63" rows="36" wrap="on" readonly="readonly" id="log_content1" style="margin: 0px; width: 709px; height: 545px; resize: none;"></textarea>
																		</div>
																	</div>
																</div>
																<!--自定规则-->
																<div id="tablet_2" style="display: none;">
																	<div id="merlinclash-iptbles" style="margin:-1px 0px 0px 0px;">
																		<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
																			<thead>
																				<tr>
																					<td colspan="2">IPtables前置分流</td>
																				</tr>
																			</thead>
																			<!--绕行大陆IP-->
																			<tr id="china_ip_route">
																				<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(17)">大陆IP不经过内核</a><span id="cirtag"></span></th>
																				<td colspan="2">
																					<div class="switch_field" style="display:table-cell;float: left;">
																						<label for="merlinclash_set_chnroute_sw">
																							<input id="merlinclash_set_chnroute_sw" type="checkbox" name="cir" class="switch" style="display: none;">
																							<div class="switch_container" >
																								<div class="switch_bar"></div>
																								<div class="switch_circle transition_style">
																									<div></div>
																								</div>
																							</div>
																						</label>
																					</div>
																				</td>
																			</tr>
																			<tr>
																				<th>自定义IPtables分流规则</th>
																				<td colspan="2">
																					<a type="button" id="merlinclash_clash_routerrules_open" class="ks_btn" style="margin-top: 8px;margin-right: 20px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('ipt_black','强制绕行规则');" >编辑强制绕行规则</a>
																					<a type="button" id="merlinclash_clash_routerrules_open" class="ks_btn" style="margin-top: 8px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('ipt_white','强制转发规则');" >编辑强制转发规则</a>
																				</td>
																			</tr>
																		</table>
																	</div>
																	<div id="custom_rule_plan">
																		<table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
																			<thead>
																				<tr>
																					<td colspan="2">自定Clash规则</td>
																				</tr>
																			</thead>
																			<tr id="cusrule_plan">
																				<th><a class="hintstyle" >自定规则模式</a></th>
																				<td colspan="2">
																					<label>
																						<input id="merlinclash_acl_plan" type="radio" name="cusruleplan" value="easy">简单模式
																						<input id="merlinclash_acl_plan" type="radio" name="cusruleplan" value="pro">专业模式
																					</label>
																					<script>
																						$("[name='cusruleplan']").on("change",
																							function (e) {
																								var mode_tag=$(e.target).val();
																								CUSRULE_MODE(mode_tag);
																							});
																						</script>
																					</td>
																				</tr>
																				<tr id="merlinclash_acl_edit_content">
																				<th>编辑自定义规则</th>
																				<td colspan="2">
																					<a type="button" id="merlinclash_clash_routerrules_open" class="ks_btn" style="margin-bottom: 8px; vertical-align: middle; cursor:pointer;" onclick="common_text_editor_open('acl','自定义规则');" >编辑自定义规则</a>
																				</td>
																			</tr>
																			</table>
																		</div>
																		<div id="merlinclash_acl_table">
																		</div>
																		<div class="apply_gen">
																		<input class="button_gen" id="delallowneracls_button" type="button" onclick="delallaclconfigs()" value="删除所有规则">
																	    </div>
																		<div id="ACL_note" style="margin:10px 0 0 5px">
																			<div><i>&nbsp;&nbsp;1.[简单模式]必须正常启动一次，才可以正常添加自定义规则。</i></div>
																			<div><i>&nbsp;&nbsp;2.本地 YAML 默认使用文件内规则，可在「编辑 YAML」中勾选叠加插件规则</i></div>
																			<div><i>&nbsp;&nbsp;4.更多说明请点击表头查看，或者参阅【<a href="https://mcreadme.gitbook.io/mc/Advanced/Custom" target="_blank"><em><u>Magic Catling帮助文档</u></em></a>】。</i></div>
																			<div><i>&nbsp;</i></div>
																		</div>
																	</div>
																</div>

																<!--访问控制-->
																<div id="tablet_9" style="display: none;">
																	<div id="nokpacllist">
																		<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" id="merlinclash_switch_table">
																			<thead>
																				<tr>
																					<td colspan="2">访问控制</td>
																				</tr>
																			</thead>
																			<tr id="wb_method_tr">
																				<th>访问控制匹配方法</th>
																				<td>
																					<select name="merlinclash_nokpacl_method" id="merlinclash_nokpacl_method" class="input_option" style="width:127px;margin:0px 0px 0px 2px;" onchange="markAccessPending();">
																						<option value="1" selected>IP + MAC匹配</option>
																						<option value="2">仅IP匹配</option>
																						<option value="3">仅MAC匹配</option>
																					</select>
																				</td>
																			</tr>
																		</table>
																		<div id="merlinclash_nokpacl_table">
																		</div>
																	</div>
																	<div id="DEVICE_note" style="margin:10px 0 0 5px">
																		<div><i>&nbsp;&nbsp;1.设备访问控制优先于 Clash 规则，修改后点击「保存并应用」</i></div>
																		<div><i>&nbsp;&nbsp;2.使用MAC地址匹配时，请关闭iPhone等设备的随机MAC地址功能。</i></div>
																		<div><i>&nbsp;&nbsp;3.IP地址匹配仅支持IPv4，无法控制设备的IPv6流量；支持CIDR格式，如：192.168.50.0/24。</i></div>
																		<div><i>&nbsp;&nbsp;4.可自定义端口范围，如：80,443,5566:6677,7777:8888。</i></div>
																		<div><i>&nbsp;</i></div>
																	</div>
																</div>
																<!--高级模式-->
																<div id="tablet_3" style="display: none;">
																	<!--补丁更新 -->
																	<div id="merlinclash-patch" style="margin:-1px 0px 0px 0px;">
																		<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" id="merlinclash_switch_table">
																			<thead>
																				<tr>
																					<td colspan="2">插件设置</td>
																				</tr>
																			</thead>
																			<tr id="mcGateway">
																				<th>MCP 网关</th>
																				<td colspan="2">
																					<select class="input_option" id="mcGatewayMode" aria-label="MCP 访问权限">
																						<option value="off">关闭</option>
																						<option value="read">只读与测速</option>
																						<option value="control">允许切换节点</option>
																					</select>
																					<a type="button" class="ks_btn" role="button" id="mcGatewayApply" href="javascript:void(0);" onclick="MCEditor.mcp(E('mcGatewayMode').value)">应用网关设置</a>
																					<span id="mcGatewayState" role="status"></span>
																					<p>仅限可信局域网使用，重新应用会更换令牌，请在离开此页前复制</p>
																					<div id="mcGatewayToken" hidden>
																						<input type="password" id="mcGatewayKey" readonly aria-label="新网关令牌" autocomplete="off" spellcheck="false">
																						<a class="ks_btn" role="button" href="javascript:void(0);" id="mcTokenToggle" aria-controls="mcGatewayKey" aria-pressed="false" onclick="MCEditor.toggleToken()">显示</a>
																						<a class="ks_btn" role="button" href="javascript:void(0);" id="mcTokenCopy" aria-live="polite" onclick="MCEditor.copyToken()">复制</a>
																					</div>
																				</td>
																			</tr>
																			<tr>
																				<th class="sp_bottom_line">实时进程守护</th>
																				<td colspan="2" class="sp_bottom_line">
																					<div class="switch_field" style="display:table-cell;float: left;">
																						<label for="merlinclash_set_watchdog_sw">
																							<input id="merlinclash_set_watchdog_sw" class="switch" type="checkbox" style="display: none;">
																							<div class="switch_container" >
																								<div class="switch_bar"></div>
																								<div class="switch_circle transition_style">
																									<div></div>
																								</div>
																							</div>
																						</label>
																					</div>
																					<div class="SimpleNote" id="head_illustrate">
																						<p>实时守护内核进程，如果进程丢失则会自动实时重新拉起进程。</p>
																						<p style="color:gold; margin-top: 8px">注意：插件本身运行稳定，通常不必开启该功能。</p>
																					</div>
																				</td>
																			</tr>
																			<tr>
																				<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(31)">开启队列请求</a></th>
																				<td colspan="2">
																					<div class="switch_field" style="display:table-cell;float: left;">
																						<label for="merlinclash_set_queue_sw">
																							<input id="merlinclash_set_queue_sw" type="checkbox" name="cir" class="switch" style="display: none;">
																							<div class="switch_container" >
																								<div class="switch_bar"></div>
																								<div class="switch_circle transition_style">
																									<div></div>
																								</div>
																							</div>
																						</label>
																					</div>
																				</td>
																			</tr>
																			<tr>
																				<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(20)">开机自启推迟时间</a></th>
																				<td colspan="2">
																					<div class="SimpleNote" id="head_illustrate">
																						<input id="merlinclash_set_startdelay_val" maxlength="3" class="input_6_table" value="120" ><span>&nbsp;秒&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;</span>
																						<label>
																						<input id="merlinclash_set_startdelay_sw" type="checkbox" name="merlinclash_set_startdelay_sw"><span>&nbsp;勾选后提交生效</span>
																						</label>
																					</div>
																					<script>
																						$("#merlinclash_set_startdelay_val").on("keyup",function(){
																							$(this).val($(this).val().replace(/[^0-9]+/,''));
																							if($(this).val().length == 1){
																								$(this).val() == '0' ? $(this).val('2') : $(this).val();
																							}
																						});
																						$("#merlinclash_set_startdelay_val").on("keydown",function(){
																							$(this).val($(this).val().replace(/[^0-9]+/,''));
																							if($(this).val().length == 1){
																								$(this).val() == '0' ? $(this).val('2') : $(this).val();
																							}
																						});
																					</script>
																				</td>
																			</tr>
																			<tr>
																				<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(13)">检查日志重试次数</a></th>
																				<td colspan="2">
																					<div class="SimpleNote" id="head_illustrate">
																						<input id="merlinclash_set_logcheck_val" maxlength="3" class="input_6_table" value="40" ><span>&nbsp;次&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;尝试次数需大于20次</span>
																						<input id="merlinclash_set_logcheck_sw" type="hidden" name="merlinclash_set_logcheck_sw">
																					</div>
																					<script>
																						$("#merlinclash_set_logcheck_val").on("keyup",function(){
																							$(this).val($(this).val().replace(/[^0-9]+/,''));
																							if($(this).val().length == 1){
																								$(this).val() == 0 ? $(this).val('40') : $(this).val();
																							}
																						});
																						$("#merlinclash_set_logcheck_val").on("keydown",function(){
																							$(this).val($(this).val().replace(/[^0-9]+/,''));
																							if($(this).val().length == 1){
																								$(this).val() == 0 ? $(this).val('40') : $(this).val();
																							}
																						});
																					</script>
																				</td>
																			</tr>
																		</table>
																	</div>
																	<div id="merlinclash-autodelay" style="margin:-1px 0px 0px 0px;">
																		<table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
																			<thead>
																				<tr>
																					<td colspan="2">内核设置</td>
																				</tr>
																			</thead>
																			<tr>
																				<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(30)">TCP连接并发</a></th>
																				<td colspan="2">
																					<div class="switch_field" style="display:table-cell;float: left;">
																						<label for="merlinclash_set_tcpcon_sw">
																							<input id="merlinclash_set_tcpcon_sw" type="checkbox" name="tcp_concurrent" class="switch" style="display: none;">
																							<div class="switch_container" >
																								<div class="switch_bar"></div>
																								<div class="switch_circle transition_style">
																									<div></div>
																								</div>
																							</div>
																						</label>
																					</div>
																				</td>
																			</tr>
																			<tr id="mix_port">
																				<th>开启http/socks代理端口</th>
																				<td colspan="2">
																					<div class="switch_field" style="display:table-cell;float: left;">
																						<label for="merlinclash_set_mixport_sw">
																							<input id="merlinclash_set_mixport_sw" type="checkbox" name="mixport" class="switch" style="display: none;">
																							<div class="switch_container"  onclick="mixport_save()" href="javascript:void(0);">
																								<div class="switch_bar"></div>
																								<div class="switch_circle transition_style">
																									<div></div>
																								</div>
																							</div>
																						</label>
																					</div>
																				</td>
																			</tr>
																			<tr>
																				<th> <a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(11)">自定义测速时间值</a></th>
																				<td colspan="2">
																					<div class="SimpleNote" id="head_illustrate">
																						<select id="merlinclash_set_interval_val" style="width:80px;margin:0px 0px 0px 2px;text-align:left;padding-left: 0px;" class="input_option">
																							<option value="60">60秒</option>
																							<option value="120">120秒</option>
																							<option value="180">180秒</option>
																							<option value="240">240秒</option>
																							<option value="300" selected>300秒</option>
																							<option value="360">360秒</option>
																							<option value="420">420秒</option>
																							<option value="480">480秒</option>
																							<option value="540">540秒</option>
																							<option value="600">600秒</option>
																						</select>
																						<label>
																						&nbsp;&nbsp;&nbsp;&nbsp;<input id="merlinclash_set_interval_sw" type="checkbox" name="merlinclash_set_interval_sw"><span>&nbsp;勾选后提交生效</span>
																						</label>
																					</div>
																				</td>
																			</tr>
																			<tr>
																				<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(16)">自定义容差值</a></th>
																				<td colspan="2">
																					<div class="SimpleNote" id="head_illustrate">
																						<select id="merlinclash_set_tolerance_val" style="width:80px;margin:0px 0px 0px 2px;text-align:left;padding-left: 0px;" class="input_option">
																							<option value="100" selected>100毫秒</option>
																							<option value="200">200毫秒</option>
																							<option value="300">300毫秒</option>
																							<option value="500">500毫秒</option>
																							<option value="1000">1000毫秒</option>
																						</select>
																						<label>
																						&nbsp;&nbsp;&nbsp;&nbsp;<input id="merlinclash_set_tolerance_sw" type="checkbox" name="merlinclash_set_tolerance_sw"><span>&nbsp;勾选后提交生效</span>
																						</label>
																					</div>
																				</td>
																			</tr>
																			<tr>
																				<th>管理面板密码</th>
																				<td colspan="2">
																					<div class="SimpleNote" id="head_illustrate">
																						<input onkeyup="value=value.replace(/[^a-zA-Z0-9]/g,'')" id="merlinclash_set_dashboard_password" class="input_15_table" placeholder="">
																					</div>
																				</td>
																			</tr>
																		</table>
																	</div>
																	<div id="tproxy" style="margin:-1px 0px 0px 0px;">
																		<table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" >
																			<thead>
																				<tr>
																					<td colspan="2">代理设置</td>
																				</tr>
																			</thead>
																			<tr>
																				<th>关闭透明代理</th>
																				<td colspan="2">
																					<div class="switch_field" style="display:table-cell;float: left;">
																						<label for="merlinclash_ipt_closeproxy_sw">
																							<input id="merlinclash_ipt_closeproxy_sw" type="checkbox" name="closeproxy" class="switch" style="display: none;">
																							<div class="switch_container" onclick="tproxy_save()" href="javascript:void(0);">
																								<div class="switch_bar"></div>
																								<div class="switch_circle transition_style">
																									<div></div>
																								</div>
																							</div>
																						</label>
																					</div>
																				</td>
																			</tr>
																			<tfoot id="tproxy_seting">
																				<tr id="ipt_proxyiot">
																					<th>代理访客/IoT网络</th>
																					<td colspan="2">
																						<div class="switch_field" style="display:table-cell;float: left;">
																							<label for="merlinclash_ipt_proxyiot_sw">
																								<input id="merlinclash_ipt_proxyiot_sw" type="checkbox" name="proxyiot" class="switch" style="display: none;">
																								<div class="switch_container" >
																									<div class="switch_bar"></div>
																									<div class="switch_circle transition_style">
																										<div></div>
																									</div>
																								</div>
																							</label>
																						</div>
																					</td>
																				</tr>
																				<tr id="dns_goclash">
																					<th>代理路由自身访问</th>
																					<td colspan="2">
																						<div class="switch_field" style="display:table-cell;float: left;">
																							<label for="merlinclash_ipt_proxyrouter_sw">
																								<input id="merlinclash_ipt_proxyrouter_sw" type="checkbox" name="dnsgoclash" class="switch" style="display: none;" >
																								<div class="switch_container" >
																									<div class="switch_bar"></div>
																									<div class="switch_circle transition_style">
																										<div></div>
																									</div>
																								</div>
																							</label>
																						</div>
																					</td>
																				</tr>
																				<!-- <tr id="mark_value">
																					<th>路由自身流量标记值</th>
																					<td colspan="2">
																						<div class="SimpleNote" id="head_illustrate">
																							<input onkeyup="this.value=this.value.replace(/[^1-9]+/,'0')" id="merlinclash_ipt_routingmark_val" maxlength="5" class="input_6_table" value="255" >
																							<em style="color: gold;">(默认值：255。不懂勿动！)</em>
																						</div>
																					</td>
																				</tr> -->
																				<tr id="Tproxy_plan">
																					<th><a class="hintstyle" >代理模式</a></th>
																					<td colspan="2">
																						<label>
																							<input id="merlinclash_ipt_tproxy_type" type="radio" name="tproxymode" value="closed" checked="checked" onclick="proxymode_change('closed')" >Redir TCP&nbsp;
																						</label>
																						<label>
																							<input id="merlinclash_ipt_tproxy_type" type="radio" name="tproxymode" value="tcp" onclick="proxymode_change('tcp')" >Tproxy TCP&nbsp;
																						</label>
																						<label>
																							<input id="merlinclash_ipt_tproxy_type" type="radio" name="tproxymode" value="udp" onclick="proxymode_change('udp')" >Redir TCP & Tproxy UDP&nbsp;
																						</label>
																						<label>
																							<input id="merlinclash_ipt_tproxy_type" type="radio" name="tproxymode" value="tcpudp" onclick="proxymode_change('tcpudp')" >Tproxy TCP & UDP
																						</label>
																						<p style="color:#FC0">&nbsp;&nbsp;1.默认模式为 Redir TCP</p>
																						<p style="color:#FC0">&nbsp;&nbsp;2.只代理TCP协议：Redir TCP 或者 Tproxy TCP</p>
																						<p style="color:#FC0">&nbsp;&nbsp;3.同时代理TCP和UDP协议：Redir TCP & Tproxy UDP 或者 Tproxy TCP & UDP</p>
																						<p style="color:#FC0">&nbsp;&nbsp;4.支持代理IPv6：TProxy TCP 或者 Tproxy TCP & UDP</p>
																					</td>
																				</tr>
																				<tr id="clash_ipv6" style="height: 30px;" >
																					<th>代理IPv6</th>
																					<td colspan="2">
																						<div class="switch_field" style="display:table-cell;float: left;">
																							<label for="merlinclash_ipt_ipv6_sw">
																								<input id="merlinclash_ipt_ipv6_sw" type="checkbox" name="ipv6" class="switch" style="display: none;">
																								<div class="switch_container" >
																									<div class="switch_bar"></div>
																									<div class="switch_circle transition_style">
																										<div></div>
																									</div>
																								</div>
																							</label>
																						</div>
																						</div>
																					</td>
																				</tr>
																			</tfoot>
																		</table>
																	</div>
																</div>

																<!--附加功能-->
																<div id="tablet_4" style="display: none;">
																	<div id="merlinclash-content-additional" style="margin:-1px 0px 0px 0px;">
																		<table style="margin:-1px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" id="merlinclash_switch_table">
																			<thead>
																				<tr>
																					<td colspan="2">组件更新</td>
																				</tr>
																			</thead>
																			<tr class="sp_bottom_line">
																						<th class="sp_bottom_line">大陆IP白名单</th>
																						<td class="sp_bottom_line" colspan="2">
																							<div class="SimpleNote" id="head_illustrate">
																								<p>大陆IP白名单 使用由Fernvenue提供的 <a href="https://github.com/fernvenue/chn-cidr-list" target="_blank"><u>CHN CIDR list</u></a>规则</p>
																								<p>&nbsp;</p>
																								<a type="button" class="ks_btn" style="cursor:pointer" onclick="chnroute_update(25)">更新大陆白名单规则</a>
																								<span id="chnroute_updata_date">上次更新时间：</span>
																							</div>
																						</td>
																					</tr>
																					<tr>
																						<th>内核版本</th>
																						<td colspan="2">
																							<a class="ks_btn mcPadded" role="button" href="javascript:void(0);" id="mcReleaseCheck" onclick="MCEditor.checkRelease()">检查更新</a>
																							<span id="mcReleaseStatus" role="status" style="margin-left:8px;color:gold">仅检查正式版，不自动更新</span>
																						</td>
																					</tr>
																					<tr>
																						<th>本地更新内核</th>
																					<td colspan="2">
																						<div class="SimpleNote" style="display:table-cell;float: left; height: 110px; line-height: 110px; margin:-40px 0;">
																							<select id="merlinclash_binary_type" style="width:80px;margin:0px 0px 0px 2px;text-align:left;padding-left: 0px;" class="input_option">
																								<option value="clash">&nbsp;Mihomo</option>
																								<!-- <option id="subc_show" value="subconverter">Subconverter</option> -->
																							</select>
																							<input type="file" id="clashbinary" size="50" name="file"/>
																							<span id="clashbinary_upload" style="display:none;">完成</span>
																							<a type="button" style="vertical-align: middle; cursor:pointer;" id="clashbinary-btn-upload" class="ks_btn" onclick="upload_clashbinary()" >上传二进制</a>
																						</div>
																					</td>
																				</tr>
																			</table>
																			<table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable" id="merlinclash_switch_table">
																				<thead>
																					<tr>
																						<td colspan="2">备份与排障</td>
																					</tr>
																				</thead>
																				<tr>
																					<th>备份/恢复内容</th>
																					<td colspan="2">
																						<label>
																						<span>基础设置:</span>
																						<input id="merlinclash_bak_set" type="checkbox" name="backup_set">
																						</label>
																						<label>
																						<span>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;订阅配置:&nbsp;&nbsp;&nbsp;</span>
																						<input id="merlinclash_bak_yaml" type="checkbox" name="backup_yaml">
																						</label>
																						<label>
																						<span>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;DNS设置:</span>
																						<input id="merlinclash_bak_dns" type="checkbox" name="backup_dns">
																						</label>
																						<label>
																						<span>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;自定义规则:</span>
																						<input id="merlinclash_bak_rule" type="checkbox" name="backup_rule">
																						</label>
																						</br>
																						<label>
																						<span>访问控制:</span>
																						<input id="merlinclash_bak_acl" type="checkbox" name="backup_acl">
																						</label>
																						<label>
																						<span>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;大陆 IP 白名单与缓存:</span>
																						<input id="merlinclash_bak_db" type="checkbox" name="backup_db">
																						</label>
																					</td>
																				</tr>
																				<tr>
																					<th>备份MC设置</th>
																					<td colspan="2">
																						<a type="button" style="vertical-align: middle; cursor:pointer;" id="clashdata-btn-download" class="ks_btn" onclick="down_clashdata('backup')" >下载备份</a>
																					</td>
																				</tr>
																				<tr>
																					<th class="sp_bottom_line">还原MC设置</th>
																					<td class="sp_bottom_line" colspan="2">
																						<div class="SimpleNote" style="display:table-cell;float: left; height: 110px; line-height: 110px; margin:-40px 0;">
																							<input type="file" style="width: 200px;margin: 0,0,0,0px;" id="clashdata" size="50" name="file"/>
																							<span id="clashdata_info" style="display:none;">完成</span>
																							<a type="button" style="vertical-align: middle; cursor:pointer;" id="clashdata-btn-upload" class="ks_btn" onclick="upload_clashdata()" >恢复备份</a>
																						</div>
																					</td>
																				</tr>
																				<tr id="clash_restart_job_tr">
																					<th>
																						<label >定时重启</label>
																					</th>
																					<td>
																						<select name="select_clash_restart" id="merlinclash_select_clash_restart" onChange="show_job()"  class="input_option" style="margin:-1 0 0 10px;">
																							<option value="1" selected>关闭</option>
																							<option value="5">每隔</option>
																							<option value="2">每天</option>
																							<option value="3">每周</option>
																							<option value="4">每月</option>
																						</select>
																						<select name="select_clash_restart_day" id="merlinclash_select_clash_restart_day" class="input_option" ></select>
																						<select name="select_clash_restart_week" id="merlinclash_select_clash_restart_week" class="input_option" ></select>
																						<select name="select_clash_restart_hour"  id="merlinclash_select_clash_restart_hour" class="input_option" ></select>
																						<select name="select_clash_restart_minute"  id="merlinclash_select_clash_restart_minute" class="input_option" ></select>
																						<select name="select_clash_restart_minute_2"  id="merlinclash_select_clash_restart_minute_2" class="input_option" ></select>
																						<input  type="button" id="merlinclash_select_clash_restart_save" class="ks_btn" style="vertical-align: middle; cursor:pointer;" onclick="clash_restart_save();" value="保存设置" />
																					</td>
																				</tr>
																				<tr>
																					<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(27)">重建服务</a></th>
																					<td colspan="2">
																						<div class="merlinclash-btn-container">
																							<a type="button" style="vertical-align: middle; cursor:pointer;" class="ks_btn mcPadded" id="selectlist" onclick="selectlist_rebuild()">重建下拉列表</a>
																						</div>
																					</td>
																				</tr>
																				<tr>
																					<th><a class="hintstyle" href="javascript:void(0);" onclick="openmcHint(25)">强制关闭插件</a></th>
																					<td colspan="2">
																						<div class="merlinclash-btn-container">
																							<a type="button" style="vertical-align: middle; cursor:pointer;" class="ks_btn mcPadded" id="hot_off" onclick="hot_off_mc()">热关闭</a>
																							<a type="button" style="vertical-align: middle; cursor:pointer;" class="ks_btn mcPadded" id="cool_off" onclick="cool_off_mc()">冷关闭</a>
																						</div>
																					</td>
																				</tr>
																				<tr>
																					<th>导出内核日志</th>
																					<td colspan="2">
																						<div class="merlinclash-btn-outputlog">
																							<a type="button" style="vertical-align: middle; cursor:pointer;" class="ks_btn mcPadded" id="outputlog" onclick="outputlog()">导出日志</a>
																						</div>
																					</td>
																				</tr>
																			</table>
																		</div>
																	</div>

																	<!--当前配置-->
																	<div id="tablet_6" style="display: none;">
																		<div id="yaml_content" class="mc_outline">
																			<p id="mcRuntimeStatus" role="status" hidden></p>
																			<input id="mcRuntimeRetry" type="button" class="button_gen" value="重新读取" onclick="yaml_view()" hidden>
																			<textarea class="sbar" wrap="off" readonly id="yaml_content1" aria-label="当前运行配置" hidden></textarea>
																		</div>
																	</div>
																	<!--底部按钮-->
																	<div class="apply_gen" id="loading_icon">
																		<img id="loadingIcon" style="display:none;" src="/images/InternetScan.gif">
																	</div>
																</td>
															</tr>
														</table>
													</div>
												</td>
											</tr>
										</table>
									</td>
									<td width="10" align="center" valign="top"></td>
								</tr>
							</table>
							<div id="footer"></div>
							<div id="loadingMask" style="display: none; position: fixed; left: 0; top: 0; width: 100%; height: 100%; background: rgba(0,0,0,0); z-index: 9999;">
								<p style="position: absolute; top: 2%; right: 0%; transform: translate(-50%, -50%); color: white;">加载中...</p>
							</div>

</body>
						</html>
