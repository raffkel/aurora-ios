import WebKit

/// То, чего не выразить правилами Safari: на YouTube реклама идёт с того же адреса, что и видео.
/// Сценарий прячет рекламные блоки и проматывает рекламный ролик к концу.
enum AdScripts {
    static let youtube = WKUserScript(source: youtubeSource, injectionTime: .atDocumentStart, forMainFrameOnly: true)

    static let youtubeSource = """
    (() => {
      if (!/(^|\\.)youtube\\.com$/.test(location.hostname)) return;
      const style = document.createElement('style');
      style.textContent = [
        'ytd-ad-slot-renderer', 'ytd-in-feed-ad-layout-renderer', 'ytd-promoted-sparkles-web-renderer',
        'ytd-banner-promo-renderer', 'ytd-statement-banner-renderer', 'ytd-display-ad-renderer',
        'ytd-promoted-video-renderer', 'ytd-companion-slot-renderer', 'ytm-promoted-sparkles-web-renderer',
        'ytm-companion-ad-renderer', 'ytm-promoted-video-renderer', 'ytm-ad-slot-renderer', 'ad-slot-renderer',
        '.ytp-ad-overlay-container', '.ytp-ad-message-container', '#player-ads', '#masthead-ad',
      ].join(',') + '{display:none!important}';
      document.documentElement.append(style);
      let muted = false;
      setInterval(() => {
        const player = document.querySelector('.ad-showing, .ad-interrupting');
        const video = document.querySelector('video');
        if (!player) {
          if (muted && video) { video.muted = false; muted = false; }
          return;
        }
        if (video) {
          if (!video.muted) { video.muted = true; muted = true; }
          if (isFinite(video.duration) && video.duration > 0) video.currentTime = video.duration;
        }
        document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button, .ytm-skip-ad-button')?.click();
      }, 300);
    })();
    """
}
