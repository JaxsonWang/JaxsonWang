<!DOCTYPE html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>软件中心 - 回环助手</title>
  <link rel="stylesheet" href="/index_style.css">
  <link rel="stylesheet" href="/form_style.css">
  <link rel="stylesheet" href="/css/element.css">
  <link rel="stylesheet" href="/res/softcenter.css">
  <script src="/js/jquery.js"></script>
  <script src="/state.js"></script>
  <script src="/general.js"></script>
  <script src="/help.js"></script>
  <script src="/popup.js"></script>
  <script src="/res/softcenter.js"></script>
  <style>
    #FormTitle .heading { display: flex; align-items: center; justify-content: space-between; margin: 12px 5px 0; }
    #FormTitle .heading .formfonttitle { margin: 0; }
    #FormTitle .heading img { width: 40px; height: 40px; }
    #app #FormTitle .splitLine { margin: 10px 0 16px 5px; }
    #FormTitle .SimpleNote { margin: 0 5px 16px; line-height: 1.8; }
    #FormTitle .plugin-author { margin: 0 5px 8px; font-size: 12px; color: inherit; }
    #FormTitle .FormTable th { width: 35%; }
    #FormTitle .FormTable label { cursor: pointer; }
    #FormTitle input[type=checkbox] { vertical-align: middle; margin-right: 6px; }
    #FormTitle .actions { display: flex; flex-wrap: wrap; justify-content: center; gap: 8px; margin: 20px 0; }
    #FormTitle input:disabled { opacity: .5; cursor: wait; }
    #FormTitle #feedback { display: none; margin: 12px 5px; white-space: pre-wrap; overflow-wrap: anywhere; }
    #FormTitle #log-panel { display: none; margin: 12px 0; }
    #app #FormTitle #log-content { display: block; width: 100%; height: 200px; min-height: 160px; margin: 0; padding: 8px; box-sizing: border-box; font-family: monospace; font-size: 12px; line-height: 1.7; resize: vertical; }
    @media (max-width: 900px) {
      #loopback-layout { width: 100% !important; margin: 0; table-layout: fixed; }
      #loopback-layout > tbody > tr > td { display: none; }
      #loopback-layout > tbody > tr > td:nth-child(3) { display: block; width: 100%; }
      #FormTitle { width: 100%; min-width: 0; margin: 0; table-layout: fixed; }
      #FormTitle .SimpleNote { width: auto; }
      #app #FormTitle .splitLine { width: auto; margin-right: 5px; }
      #FormTitle .FormTable { width: 100%; table-layout: fixed; }
    }
  </style>
  <script>
    var busy = false;
    function menu_hook() {
      tabtitle[tabtitle.length - 1] = ['', '回环助手'];
      tablink[tablink.length - 1] = ['', 'Module_loopback.asp'];
    }
    function init() {
      var skin = '<% nvram_get("sc_skin"); %>'.toUpperCase();
      if (skin === 'TX') skin = 'TS';
      if (['ASUSWRT', 'ROG', 'TS', 'TUF'].indexOf(skin) !== -1) document.body.setAttribute('skin', skin);
      show_menu(menu_hook);
      request('status');
    }
    function feedback(message) {
      var element = document.getElementById('feedback');
      element.textContent = message;
      element.style.display = message ? 'block' : 'none';
    }
    function renderStatus(text, keepFeedback) {
      if (!keepFeedback) feedback('');
      var fields = {};
      text.split('\n').forEach(function (line) {
        var separator = line.indexOf('：');
        if (separator !== -1) fields[line.slice(0, separator)] = line.slice(separator + 1);
      });
      document.getElementById('service-enable').checked = fields['开机启动'] === '1';
      document.getElementById('remote-enable').checked = fields['远程开关'] === '1';
      document.getElementById('remote-client').value = fields['远程客户端'] || '10.6.0.2';
      var remoteStatus = '未开启';
      if (fields['远程接口']) {
        remoteStatus = '已接入 ' + fields['远程接口'] + '，仅允许 ' + fields['远程生效客户端'];
      } else if (fields['远程开关'] === '1') {
        remoteStatus = (fields['进程'] || '').indexOf('运行中') === 0 ? '等待 WireGuard 路由就绪' : '服务已停止';
      }
      document.getElementById('remote-status').textContent = remoteStatus;
      if (fields['远程提示']) feedback(fields['远程提示']);
      document.getElementById('run-status').textContent = fields['进程'] || '状态未知';
      document.getElementById('lan-status').textContent = fields['来源接口'] ? '主 LAN（' + fields['来源接口'] + '）' : '主 LAN';
      document.getElementById('packets').textContent = '送入 ' + (fields['送入回环'] || '0 包') + ' / 回送 ' + (fields['反射回送'] || '0 包');
      if (fields['最近错误']) feedback(fields['最近错误']);
    }
    function applySettings(button) {
      request(document.getElementById('service-enable').checked ? 'start' : 'stop', button);
    }
    function toggleLogs() {
      var panel = document.getElementById('log-panel');
      var open = panel.style.display !== 'block';
      panel.style.display = open ? 'block' : 'none';
      document.getElementById('log-toggle').value = open ? '收起日志' : '查看日志';
      if (open) request('logs');
    }
    function request(action, button, keepFeedback) {
      if (busy) return;
      var fields = {};
      if (action === 'start' || action === 'stop') {
        var client = document.getElementById('remote-client').value.trim();
        if (action === 'start' && document.getElementById('remote-enable').checked &&
          (!/^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$/.test(client) || client.split('.').some(function (part) { return Number(part) > 255 || (part.length > 1 && part[0] === '0'); }))) {
          feedback('请填写单个 WireGuard 客户端 IPv4 地址');
          return;
        }
        fields = {loopback_remote_enable: document.getElementById('remote-enable').checked ? '1' : '0', loopback_remote_client: client};
      }
      busy = true;
      $('#FormTitle input').prop('disabled', true);
      var changingService = action === 'start' || action === 'stop' || action === 'restart';
      var clearingLogs = action === 'clear_logs';
      var originalLabel = button ? button.value : '';
      if (changingService || clearingLogs) {
        feedback('');
        if (button) button.value = clearingLogs ? '正在清空…' : (action === 'restart' ? '正在重启…' : '正在应用…');
      }
      var refreshAfterFailure = false;
      var refreshLogs = action !== 'logs' && !clearingLogs;
      $.ajax({
        url: '/_api/', type: 'POST', dataType: 'json', timeout: 20000,
        data: JSON.stringify({id: Math.floor(Math.random() * 90000000) + 10000000, method: 'loopback_api.sh', params: [action], fields: fields}),
        success: function (response) {
          if (typeof response.result !== 'string') {
            feedback('状态响应格式不正确，请刷新页面');
            return;
          }
          if (action === 'logs') {
            document.getElementById('log-content').value = response.result;
          } else if (response.result.indexOf('操作失败：') === 0) {
            feedback(response.result);
            refreshAfterFailure = changingService;
          } else if (clearingLogs) {
            document.getElementById('log-content').value = '';
            feedback(response.result);
            refreshLogs = true;
          } else {
            renderStatus(response.result, keepFeedback);
          }
        },
        error: function () { feedback('请求失败，请刷新状态确认服务是否已完成操作'); },
        complete: function () {
          busy = false;
          $('#FormTitle input').prop('disabled', false);
          if (button) button.value = originalLabel;
          if (refreshAfterFailure) request('status', null, true);
          else if (refreshLogs && document.getElementById('log-panel').style.display === 'block') request('logs');
        }
      });
    }
  </script>
</head>
<body id="app" skin="ASUSWRT" onload="init();">
  <div id="TopBanner"></div><div id="Loading" class="popup_bg"></div>
  <table id="loopback-layout" class="content" align="center" cellpadding="0" cellspacing="0"><tr>
    <td width="17"></td>
    <td valign="top" width="202"><div id="mainMenu"></div><div id="subMenu"></div></td>
    <td valign="top"><div id="tabMenu" class="submenuBlock"></div>
      <table id="FormTitle" width="760" border="0" cellpadding="5" cellspacing="0" class="FormTitle"><tr><td bgcolor="#4D595D" valign="top">
        <div class="heading">
          <div class="formfonttitle">回环助手 - 0.2.2</div>
          <a href="/Module_Softcenter.asp" title="返回软件中心"><img src="/images/backprev.png" alt="返回软件中心"></a>
        </div>
        <div class="splitLine"></div>
        <div class="plugin-author">作者：淮城一只猫</div>
        <div class="SimpleNote">为侧载应用提供本机回环，手机无需另开回环 VPN<br>在家连接主 LAN 的 Wi-Fi，外出可通过支持回送连接的 WireGuard 客户端接入<br>在应用支持的连接设置中使用设备地址 <b>10.7.0.1</b><br>若提供「Use Local VPN」，关闭该选项后手动刷新应用，确认有效期延长</div>
        <table width="100%" border="0" cellpadding="4" cellspacing="0" class="FormTable">
          <tr><th>插件开关</th><td><label><input id="service-enable" type="checkbox">启用回环，随路由器自动启动</label></td></tr>
          <tr><th>运行状态</th><td id="run-status" role="status" aria-live="polite">正在读取…</td></tr>
          <tr><th>回环地址</th><td>10.7.0.1</td></tr>
          <tr><th>适用网络</th><td id="lan-status">主 LAN</td></tr>
          <tr><th>远程回环</th><td><label><input id="remote-enable" type="checkbox">允许指定 WireGuard 客户端</label></td></tr>
          <tr><th><label for="remote-client">WireGuard 客户端 IPv4</label></th><td><input id="remote-client" class="input_ss_table" type="text" value="10.6.0.2" maxlength="15" inputmode="decimal"><br>填写手机的 WireGuard 隧道 IPv4，如 10.6.0.2，不是路由器地址或 10.7.0.1</td></tr>
          <tr><th>远程状态</th><td id="remote-status" role="status" aria-live="polite">未开启</td></tr>
          <tr><th>回环统计</th><td id="packets">送入 0 包 / 回送 0 包</td></tr>
        </table>
        <div id="feedback" class="SimpleNote" role="alert"></div>
        <div class="actions">
          <input type="button" class="button_gen" value="应用设置" onclick="applySettings(this);">
          <input type="button" class="button_gen" value="重启服务" onclick="request('restart', this);">
          <input type="button" class="button_gen" value="刷新状态" onclick="request('status');">
          <input id="log-toggle" type="button" class="button_gen" value="查看日志" onclick="toggleLogs();">
          <input type="button" class="button_gen" value="清空日志" onclick="request('clear_logs', this);">
        </div>
        <div id="log-panel"><textarea id="log-content" class="input_ss_table" rows="9" readonly aria-label="运行日志" spellcheck="false"></textarea></div>
      </td></tr></table>
    </td><td width="10"></td>
  </tr></table>
  <div id="footer"></div>
</body>
</html>
