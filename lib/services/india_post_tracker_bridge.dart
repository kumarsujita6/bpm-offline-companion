import 'dart:convert';

/// JavaScript bridge scripts for driving the hidden India Post tracking WebView
/// without ever bypassing CAPTCHAs (the CAPTCHA image/prompt is strictly extracted
/// so the human operator enters it in Flutter's native UI).
class IndiaPostTrackerBridge {
  IndiaPostTrackerBridge._();

  static const String officialTrackingUrl =
      'https://www.indiapost.gov.in/_layouts/15/DOP.Portal.Tracking/TrackConsignment.aspx';

  static const String androidChromeUserAgent =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static const String serverUnavailableMessage =
      'India Post server is temporarily unavailable. Please tap Retry in a few minutes.';

  static const String jsChannelName = 'TrackingBridge';

  static bool isServerErrorStatusCode(int? statusCode) =>
      statusCode != null && statusCode >= 500;

  static bool containsServerUnavailableError(String text) {
    final normalized = text.toLowerCase();
    return normalized.contains('502 - bad gateway') ||
        normalized.contains('502 bad gateway') ||
        normalized.contains('service unavailable');
  }

  /// Reads the document title and body text to detect gateway/service errors.
  static const String readPageTextScript = r'''
(function() {
  var title = document.title || '';
  var body = document.body ? (document.body.innerText || document.body.textContent || '') : '';
  return (title + '\n' + body).slice(0, 4000);
})();
''';

  /// Base DOM helper definitions + CAPTCHA prompt extraction.
  static const String extractCaptchaScript = r'''
(function() {
  if (!window.__bpmHelpersInstalled) {
    window.__bpmHelpersInstalled = true;

    window.__bpmPost = function(payload) {
      try {
        if (window.TrackingBridge && typeof window.TrackingBridge.postMessage === 'function') {
          window.TrackingBridge.postMessage(JSON.stringify(payload));
        }
      } catch (_) {}
    };

    window.__bpmVisible = function(el) {
      if (!el) return false;
      var style = window.getComputedStyle(el);
      if (!style) return true;
      return style.display !== 'none' && style.visibility !== 'hidden' && style.opacity !== '0';
    };

    window.__bpmFindConsignmentInput = function() {
      var selectors = [
        'input[id*="txtArticle" i]',
        'input[id*="Consignment" i]',
        'input[name*="Consignment" i]',
        'input[placeholder*="Consignment" i]',
        'input[aria-label*="Consignment" i]',
        'input[id*="Track" i][type="text"]',
        'input[maxlength="13"]'
      ];
      for (var s = 0; s < selectors.length; s++) {
        var nodes = document.querySelectorAll(selectors[s]);
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          var meta = (el.id + ' ' + el.name + ' ' + (el.placeholder || '')).toLowerCase();
          if (meta.indexOf('captcha') !== -1) continue;
          if (!el.disabled && el.type !== 'hidden') return el;
        }
      }
      var allText = document.querySelectorAll('input[type="text"], input:not([type])');
      for (var j = 0; j < allText.length; j++) {
        var inp = allText[j];
        var m = (inp.id + ' ' + inp.name + ' ' + (inp.placeholder || '')).toLowerCase();
        if (m.indexOf('captcha') === -1 && m.indexOf('searchbox') === -1 && window.__bpmVisible(inp)) {
          return inp;
        }
      }
      return null;
    };

    window.__bpmFindCaptchaInput = function() {
      var selectors = [
        'input[id*="txtCaptcha" i]',
        'input[id*="Captcha" i]',
        'input[name*="Captcha" i]',
        'input[placeholder*="Captcha" i]',
        'input[placeholder*="character" i]',
        'input[placeholder*="result" i]',
        'input[placeholder*="answer" i]',
        'input[id*="SecurityCode" i]',
        'input[id*="Verif" i]'
      ];
      for (var s = 0; s < selectors.length; s++) {
        var nodes = document.querySelectorAll(selectors[s]);
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          if (!el.disabled && el.type !== 'hidden') return el;
        }
      }
      return null;
    };

    window.__bpmFindTrackButton = function() {
      var selectors = [
        'input[id*="btnSearch" i]',
        'button[id*="btnSearch" i]',
        'input[id*="btnTrack" i]',
        'button[id*="btnTrack" i]',
        'input[value*="Track Now" i]',
        'input[value*="Search" i]',
        'button[type="submit"]',
        'input[type="submit"]'
      ];
      for (var s = 0; s < selectors.length; s++) {
        var nodes = document.querySelectorAll(selectors[s]);
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          var label = ((el.value || el.innerText || el.id || '') + '').toLowerCase();
          if (label.indexOf('reset') !== -1 || label.indexOf('clear') !== -1) continue;
          if (!el.disabled && window.__bpmVisible(el)) return el;
        }
      }
      return null;
    };

    window.__bpmFindRefreshButton = function() {
      var selectors = [
        'a[id*="Refresh" i]',
        'input[id*="Refresh" i]',
        'button[id*="Refresh" i]',
        'img[id*="Refresh" i]',
        'a[title*="Refresh" i]',
        'button[title*="Refresh" i]',
        'a[onclick*="captcha" i]',
        '[class*="refresh-captcha" i]',
        '[id*="btnCaptcha" i]'
      ];
      for (var s = 0; s < selectors.length; s++) {
        var nodes = document.querySelectorAll(selectors[s]);
        for (var i = 0; i < nodes.length; i++) {
          if (window.__bpmVisible(nodes[i])) return nodes[i];
        }
      }
      return null;
    };

    window.__bpmFindCaptchaImage = function() {
      var selectors = [
        'img[id*="Captcha" i]',
        'img[src*="Captcha" i]',
        'img[alt*="Captcha" i]',
        'img[id*="imgSec" i]',
        'div[id*="Captcha" i] img',
        'div[class*="captcha" i] img'
      ];
      for (var s = 0; s < selectors.length; s++) {
        var nodes = document.querySelectorAll(selectors[s]);
        for (var i = 0; i < nodes.length; i++) {
          var img = nodes[i];
          var meta = ((img.id || '') + ' ' + (img.alt || '') + ' ' + (img.title || '')).toLowerCase();
          if (meta.indexOf('refresh') !== -1 || meta.indexOf('audio') !== -1 || meta.indexOf('speaker') !== -1) {
            continue;
          }
          if (window.__bpmVisible(img)) return img;
        }
      }
      return null;
    };

    window.__bpmFindCaptchaTextPrompt = function() {
      var selectors = [
        'span[id*="lblCaptcha" i]',
        'span[id*="Captcha" i]',
        'label[id*="Captcha" i]',
        'div[id*="Captcha" i] span',
        'div[class*="captcha" i] span',
        'span[id*="Math" i]',
        'p[id*="Captcha" i]'
      ];
      for (var s = 0; s < selectors.length; s++) {
        var nodes = document.querySelectorAll(selectors[s]);
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          if (!window.__bpmVisible(el)) continue;
          var txt = (el.innerText || el.textContent || '').replace(/\s+/g, ' ').trim();
          if (!txt) continue;
          var lower = txt.toLowerCase();
          if (lower.indexOf('invalid') !== -1 || lower.indexOf('please enter') === 0 || lower.length > 90) {
            continue;
          }
          return txt;
        }
      }
      return '';
    };

    window.__bpmFindErrorMessage = function() {
      var selectors = [
        '[id*="lblError" i]',
        '[id*="lblMsg" i]',
        '[id*="ErrorMessage" i]',
        '[id*="lblValidation" i]',
        '.alert-danger',
        '.text-danger',
        '.ms-error',
        '[id*="rfv" i]',
        '[id*="cvCaptcha" i]'
      ];
      for (var s = 0; s < selectors.length; s++) {
        var nodes = document.querySelectorAll(selectors[s]);
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          if (!window.__bpmVisible(el)) continue;
          var txt = (el.innerText || el.textContent || '').replace(/\s+/g, ' ').trim();
          if (txt && txt !== '*' && txt.length >= 4) {
            return txt;
          }
        }
      }
      var bodyText = (document.body ? document.body.innerText : '') || '';
      var patterns = [
        /Consignment details not found[^\n]*/i,
        /No record found[^\n]*/i,
        /Invalid Captcha[^\n]*/i,
        /Please enter valid[^\n]*/i,
        /Incorrect Captcha[^\n]*/i
      ];
      for (var p = 0; p < patterns.length; p++) {
        var m = bodyText.match(patterns[p]);
        if (m && m[0]) return m[0].trim();
      }
      return '';
    };

    window.__bpmExtractTrackingData = function() {
      var tables = document.querySelectorAll('table');
      var summary = {
        bookedAt: '',
        bookedOn: '',
        destinationPincode: '',
        tariff: '',
        articleType: '',
        deliveryLocation: '',
        currentStatus: ''
      };
      var events = [];

      function setSummaryField(rawLabel, rawVal) {
        var label = (rawLabel || '').replace(/[:\s]+/g, ' ').trim().toLowerCase();
        var val = (rawVal || '').replace(/\s+/g, ' ').trim();
        if (!label || !val) return;
        if (label.indexOf('booked at') !== -1) summary.bookedAt = val;
        else if (label.indexOf('booked on') !== -1) summary.bookedOn = val;
        else if (label.indexOf('destination pin') !== -1) summary.destinationPincode = val;
        else if (label.indexOf('tariff') !== -1) summary.tariff = val;
        else if (label.indexOf('article type') !== -1) summary.articleType = val;
        else if (label.indexOf('delivery location') !== -1) summary.deliveryLocation = val;
        else if (label.indexOf('current status') !== -1 || label.indexOf('delivery confirmed') !== -1) {
          summary.currentStatus = val;
        }
      }

      for (var t = 0; t < tables.length; t++) {
        var tbl = tables[t];
        var rows = tbl.querySelectorAll('tr');
        if (!rows || rows.length === 0) continue;

        // Check if this table is an events table by inspecting header row.
        var headerCells = rows[0].querySelectorAll('th, td');
        var headerMap = {};
        var isEventTable = false;
        for (var h = 0; h < headerCells.length; h++) {
          var hText = (headerCells[h].innerText || '').replace(/\s+/g, ' ').trim().toLowerCase();
          if (hText === 'date' || hText.indexOf('event date') !== -1) headerMap.date = h;
          else if (hText === 'time' || hText.indexOf('event time') !== -1) headerMap.time = h;
          else if (hText.indexOf('office') !== -1 || hText.indexOf('location') !== -1) headerMap.office = h;
          else if (hText.indexOf('event') !== -1 || hText.indexOf('status') !== -1) headerMap.event = h;
        }

        if (headerMap.date !== undefined && headerMap.event !== undefined && rows.length > 1) {
          isEventTable = true;
          for (var r = 1; r < rows.length; r++) {
            var cells = rows[r].querySelectorAll('td');
            if (cells.length < 2) continue;
            var d = headerMap.date !== undefined && cells[headerMap.date] ? cells[headerMap.date].innerText.trim() : '';
            var tm = headerMap.time !== undefined && cells[headerMap.time] ? cells[headerMap.time].innerText.trim() : '';
            var ofc = headerMap.office !== undefined && cells[headerMap.office] ? cells[headerMap.office].innerText.trim() : '';
            var ev = headerMap.event !== undefined && cells[headerMap.event] ? cells[headerMap.event].innerText.trim() : '';
            if (d || tm || ofc || ev) {
              events.push({ date: d, time: tm, office: ofc, event: ev });
            }
          }
        }

        if (!isEventTable) {
          // Summary table can have 2 cells (label, val) or 4 cells (label, val, label, val) per row.
          for (var sr = 0; sr < rows.length; sr++) {
            var sCells = rows[sr].querySelectorAll('td, th');
            for (var sc = 0; sc + 1 < sCells.length; sc += 2) {
              setSummaryField(sCells[sc].innerText, sCells[sc + 1].innerText);
            }
          }
        }
      }

      // Fallback: inspect common ASP.NET span IDs used in India Post SharePoint tracking templates.
      function pickId(selector) {
        var el = document.querySelector(selector);
        return el ? (el.innerText || el.textContent || '').replace(/\s+/g, ' ').trim() : '';
      }
      if (!summary.bookedAt) summary.bookedAt = pickId('[id*="lblBookedAt" i], [id*="BookedAt" i]');
      if (!summary.bookedOn) summary.bookedOn = pickId('[id*="lblBookedOn" i], [id*="BookedOn" i]');
      if (!summary.destinationPincode) {
        summary.destinationPincode = pickId('[id*="lblDestPin" i], [id*="DestinationPin" i], [id*="DestPincode" i]');
      }
      if (!summary.tariff) summary.tariff = pickId('[id*="lblTariff" i], [id*="Tariff" i]');
      if (!summary.articleType) summary.articleType = pickId('[id*="lblArticleType" i], [id*="ArticleType" i]');
      if (!summary.deliveryLocation) {
        summary.deliveryLocation = pickId('[id*="lblDelLoc" i], [id*="DeliveryLoc" i]');
      }

      // Check standalone status banners/labels
      if (!summary.currentStatus) {
        var statusEl = document.querySelector('[id*="lblStatus" i], [id*="CurrentStatus" i], [class*="current-status" i]');
        if (statusEl && window.__bpmVisible(statusEl)) {
          summary.currentStatus = (statusEl.innerText || '').replace(/\s+/g, ' ').trim();
        }
      }

      var hasSummary = !!(summary.bookedAt || summary.bookedOn || summary.articleType || summary.deliveryLocation);
      if (events.length === 0 && !hasSummary) {
        return null;
      }

      var consignmentInput = window.__bpmFindConsignmentInput();
      return {
        type: 'result',
        consignmentNumber: consignmentInput ? (consignmentInput.value || '').trim().toUpperCase() : '',
        summary: summary,
        events: events
      };
    };

    window.__bpmCheckServerUnavailable = function() {
      var title = document.title || '';
      var body = document.body ? (document.body.innerText || document.body.textContent || '') : '';
      var text = (title + '\n' + body).toLowerCase();
      return text.indexOf('502 - bad gateway') !== -1 ||
             text.indexOf('502 bad gateway') !== -1 ||
             text.indexOf('service unavailable') !== -1;
    };

    window.__bpmExtractCaptcha = function(attempt) {
      attempt = attempt || 0;
      if (window.__bpmCheckServerUnavailable()) {
        window.__bpmPost({
          type: 'status',
          state: 'server_unavailable',
          message: 'India Post server is temporarily unavailable. Please tap Retry in a few minutes.'
        });
        return;
      }
      var promptText = window.__bpmFindCaptchaTextPrompt();
      var img = window.__bpmFindCaptchaImage();
      var hasCaptchaInput = !!window.__bpmFindCaptchaInput();
      var hasConsignmentInput = !!window.__bpmFindConsignmentInput();

      if (img) {
        if (!img.complete || img.naturalWidth === 0) {
          if (attempt < 10) {
            setTimeout(function() { window.__bpmExtractCaptcha(attempt + 1); }, 350);
            return;
          }
          window.__bpmPost({
            type: 'captcha',
            mode: 'fallback',
            promptText: promptText || 'CAPTCHA image did not load yet. Tap Refresh CAPTCHA or View Official Page.',
            ready: false
          });
          return;
        }
        try {
          var src = img.src || '';
          var dataUrl = '';
          if (src.indexOf('data:image/') === 0) {
            dataUrl = src;
          } else {
            var canvas = document.createElement('canvas');
            canvas.width = img.naturalWidth;
            canvas.height = img.naturalHeight;
            var ctx = canvas.getContext('2d');
            ctx.fillStyle = '#FFFFFF';
            ctx.fillRect(0, 0, canvas.width, canvas.height);
            ctx.drawImage(img, 0, 0);
            dataUrl = canvas.toDataURL('image/png');
          }
          window.__bpmPost({
            type: 'captcha',
            mode: 'image',
            imageDataUrl: dataUrl,
            promptText: promptText,
            ready: true
          });
          return;
        } catch (err) {
          window.__bpmPost({
            type: 'captcha',
            mode: 'fallback',
            promptText: 'Could not capture CAPTCHA image safely. Tap "View Official Page" to track directly.',
            ready: false
          });
          return;
        }
      }

      if (promptText) {
        var mode = /[+\-×*÷]/.test(promptText) || /expression|calculate|evaluate/i.test(promptText)
          ? 'math'
          : 'text';
        window.__bpmPost({
          type: 'captcha',
          mode: mode,
          promptText: promptText,
          ready: true
        });
        return;
      }

      if (!hasConsignmentInput && attempt < 10) {
        setTimeout(function() { window.__bpmExtractCaptcha(attempt + 1); }, 400);
        return;
      }

      window.__bpmPost({
        type: 'captcha',
        mode: hasCaptchaInput ? 'fallback' : 'none',
        promptText: hasCaptchaInput
          ? 'Enter CAPTCHA shown on the official page (tap "View Official Page" if not visible).'
          : 'Waiting for India Post page CAPTCHA prompt...',
        ready: hasConsignmentInput
      });
    };
  }

  window.__bpmExtractCaptcha(0);
})();
''';

  /// Clicks the portal's refresh CAPTCHA control and re-extracts the new prompt.
  static const String refreshCaptchaScript = r'''
(function() {
  if (typeof window.__bpmFindRefreshButton === 'function') {
    var btn = window.__bpmFindRefreshButton();
    if (btn) {
      btn.click();
      setTimeout(function() {
        if (typeof window.__bpmExtractCaptcha === 'function') {
          window.__bpmExtractCaptcha(0);
        }
      }, 650);
      return;
    }
  }
  if (typeof window.__bpmExtractCaptcha === 'function') {
    window.__bpmExtractCaptcha(0);
  }
})();
''';

  /// Checks whether the current DOM already shows tracking results or a validation error
  /// (useful after an ASP.NET full postback triggers WebView `onPageFinished`).
  static const String inspectPostSubmitDomScript = r'''
(function() {
  if (typeof window.__bpmCheckServerUnavailable === 'function' && window.__bpmCheckServerUnavailable()) {
    window.__bpmPost({
      type: 'status',
      state: 'server_unavailable',
      message: 'India Post server is temporarily unavailable. Please tap Retry in a few minutes.'
    });
    return;
  }
  if (typeof window.__bpmFindErrorMessage === 'function') {
    var err = window.__bpmFindErrorMessage();
    if (err) {
      window.__bpmPost({
        type: 'error',
        message: err,
        shouldRefreshCaptcha: true
      });
      return;
    }
  }
  if (typeof window.__bpmExtractTrackingData === 'function') {
    var data = window.__bpmExtractTrackingData();
    if (data) {
      window.__bpmPost(data);
    }
  }
})();
''';

  /// Builds safe JS that populates consignment & CAPTCHA inputs, clicks Track, and observes result/error.
  static String buildSubmitScript({
    required String consignmentNumber,
    required String captchaValue,
  }) {
    final safeConsignment = jsonEncode(consignmentNumber.trim().toUpperCase());
    final safeCaptcha = jsonEncode(captchaValue.trim());

    return '''
(function() {
  var consignmentNo = $safeConsignment;
  var captchaVal = $safeCaptcha;

  if (typeof window.__bpmFindConsignmentInput !== 'function') {
    if (window.TrackingBridge) {
      window.TrackingBridge.postMessage(JSON.stringify({
        type: 'error',
        message: 'India Post page is still initializing. Please wait or reload.',
        shouldRefreshCaptcha: false
      }));
    }
    return;
  }

  var consignmentInput = window.__bpmFindConsignmentInput();
  var captchaInput = window.__bpmFindCaptchaInput();
  var trackBtn = window.__bpmFindTrackButton();

  if (!consignmentInput || !trackBtn) {
    window.__bpmPost({
      type: 'error',
      message: 'Could not locate tracking form fields. Tap "View Official Page" to track directly.',
      shouldRefreshCaptcha: false
    });
    return;
  }

  function setNativeValue(el, val) {
    el.focus();
    el.value = val;
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
    el.blur();
  }

  setNativeValue(consignmentInput, consignmentNo);
  if (captchaInput) {
    setNativeValue(captchaInput, captchaVal);
  }

  window.__bpmSubmitToken = (window.__bpmSubmitToken || 0) + 1;
  var activeToken = window.__bpmSubmitToken;
  var preData = window.__bpmExtractTrackingData();
  var preSnap = preData ? JSON.stringify(preData) : '';
  var preErr = window.__bpmFindErrorMessage() || '';
  var ticks = 0;

  function checkDomOutcome(fromEndRequest) {
    if (window.__bpmSubmitToken !== activeToken) return true;
    if (typeof window.__bpmCheckServerUnavailable === 'function' && window.__bpmCheckServerUnavailable()) {
      window.__bpmPost({
        type: 'status',
        state: 'server_unavailable',
        message: 'India Post server is temporarily unavailable. Please tap Retry in a few minutes.'
      });
      return true;
    }
    var err = window.__bpmFindErrorMessage();
    if (err && (err !== preErr || ticks >= 2 || fromEndRequest)) {
      window.__bpmPost({
        type: 'error',
        message: err,
        shouldRefreshCaptcha: true
      });
      return true;
    }
    var data = window.__bpmExtractTrackingData();
    if (data) {
      var curSnap = JSON.stringify(data);
      if (fromEndRequest || preSnap === '' || curSnap !== preSnap || ticks >= 8) {
        data.consignmentNumber = consignmentNo;
        window.__bpmPost(data);
        return true;
      }
    }
    return false;
  }

  try {
    if (window.Sys && window.Sys.WebForms && window.Sys.WebForms.PageRequestManager) {
      var prm = window.Sys.WebForms.PageRequestManager.getInstance();
      if (prm && typeof prm.add_endRequest === 'function' && !window.__bpmEndRequestHooked) {
        window.__bpmEndRequestHooked = true;
        prm.add_endRequest(function() {
          setTimeout(function() { checkDomOutcome(true); }, 120);
        });
      }
    }
  } catch (_) {}

  if (window.__bpmPollTimer) {
    clearInterval(window.__bpmPollTimer);
  }

  window.__bpmPollTimer = setInterval(function() {
    ticks += 1;
    if (window.__bpmSubmitToken !== activeToken) {
      clearInterval(window.__bpmPollTimer);
      return;
    }
    if (checkDomOutcome(false)) {
      clearInterval(window.__bpmPollTimer);
      return;
    }
    if (ticks >= 60) {
      clearInterval(window.__bpmPollTimer);
      window.__bpmPost({
        type: 'error',
        message: 'Timed out waiting for India Post response. Check internet or tap "View Official Page".',
        shouldRefreshCaptcha: true
      });
    }
  }, 350);

  trackBtn.click();
})();
''';
  }
}
