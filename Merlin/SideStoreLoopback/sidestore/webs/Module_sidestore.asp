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
      tablink[tablink.length - 1] = ['', 'Module_sidestore.asp'];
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
    function renderStatus(text) {
      var fields = {};
      text.split('\n').forEach(function (line) {
        var separator = line.indexOf('：');
        if (separator !== -1) fields[line.slice(0, separator)] = line.slice(separator + 1);
      });
      document.getElementById('service-enable').checked = fields['开机启动'] === '1';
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
    function request(action, button) {
      if (busy) return;
      busy = true;
      $('#FormTitle input').prop('disabled', true);
      var changingService = action === 'start' || action === 'stop' || action === 'restart';
      var originalLabel = button ? button.value : '';
      if (changingService) {
        feedback('');
        if (button) button.value = action === 'restart' ? '正在重启…' : '正在应用…';
      }
      var refreshAfterFailure = false;
      $.ajax({
        url: '/_api/', type: 'POST', dataType: 'json', timeout: 20000,
        data: JSON.stringify({id: Math.floor(Math.random() * 90000000) + 10000000, method: 'sidestore_loopback_api.sh', params: [action], fields: {}}),
        success: function (response) {
          if (typeof response.result !== 'string') {
            feedback('状态响应格式不正确，请刷新页面');
            return;
          }
          if (action === 'logs') {
            document.getElementById('log-content').value = response.result;
          } else if (response.result.indexOf('操作失败：') === 0) {
            feedback(response.result);
            refreshAfterFailure = true;
          } else {
            renderStatus(response.result);
          }
        },
        error: function () { feedback('请求失败，请刷新状态确认服务是否已完成操作'); },
        complete: function () {
          busy = false;
          $('#FormTitle input').prop('disabled', false);
          if (button) button.value = originalLabel;
          if (refreshAfterFailure) request('status');
          else if (action !== 'logs' && document.getElementById('log-panel').style.display === 'block') request('logs');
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
          <div class="formfonttitle">回环助手 - 0.1.5</div>
          <a href="/Module_Softcenter.asp" title="返回软件中心"><img src="/images/backprev.png" alt="返回软件中心"></a>
        </div>
        <div class="splitLine"></div>
        <div class="plugin-author">作者：淮城一只猫</div>
        <div class="SimpleNote">为 SideStore、LiveContainer 提供局域网回环，手机无需另开回环 VPN<br>手机连接主 LAN 的 Wi-Fi，在应用支持的连接设置中使用设备地址 <b>10.7.0.1</b><br>若提供「Use Local VPN」，关闭该选项后手动刷新应用，确认有效期延长</div>
        <table width="100%" border="0" cellpadding="4" cellspacing="0" class="FormTable">
          <tr><th>插件开关</th><td><label><input id="service-enable" type="checkbox">启用回环，随路由器自动启动</label></td></tr>
          <tr><th>运行状态</th><td id="run-status" role="status" aria-live="polite">正在读取…</td></tr>
          <tr><th>回环地址</th><td>10.7.0.1</td></tr>
          <tr><th>适用网络</th><td id="lan-status">主 LAN</td></tr>
          <tr><th>回环统计</th><td id="packets">送入 0 包 / 回送 0 包</td></tr>
        </table>
        <div id="feedback" class="SimpleNote" role="alert"></div>
        <div class="actions">
          <input type="button" class="button_gen" value="应用设置" onclick="applySettings(this);">
          <input type="button" class="button_gen" value="重启服务" onclick="request('restart', this);">
          <input type="button" class="button_gen" value="刷新状态" onclick="request('status');">
          <input id="log-toggle" type="button" class="button_gen" value="查看日志" onclick="toggleLogs();">
        </div>
        <div id="log-panel"><textarea id="log-content" class="input_ss_table" rows="9" readonly aria-label="运行日志" spellcheck="false"></textarea></div>
      </td></tr></table>
    </td><td width="10"></td>
  </tr></table>
  <div id="footer"></div>
</body>
</html>
