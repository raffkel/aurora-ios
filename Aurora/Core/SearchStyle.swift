/// Вид страницы поиска: те же цвета и шрифт, что у программы. Размеры в rem следуют за размером текста в «Настройках».
enum SearchStyle {
    static let fonts = ["Onest-Regular", "Onest-Medium", "Onest-SemiBold", "Onest-Bold", "Onest-ExtraBold"]

    static let css = """
    @font-face { font-family: Onest; font-weight: 400; src: url(aurora://search/Onest-Regular.ttf); }
    @font-face { font-family: Onest; font-weight: 500; src: url(aurora://search/Onest-Medium.ttf); }
    @font-face { font-family: Onest; font-weight: 600; src: url(aurora://search/Onest-SemiBold.ttf); }
    @font-face { font-family: Onest; font-weight: 700; src: url(aurora://search/Onest-Bold.ttf); }
    @font-face { font-family: Onest; font-weight: 800; src: url(aurora://search/Onest-ExtraBold.ttf); }
    :root { --bg: #050507; --panel: #14141C; --text: #F4F5F8; --text-2: #A2A6B6; --text-3: #868B9E; --accent: #8F81FF; --ring: rgba(143,129,255,.45); --soft: rgba(143,129,255,.16); --fill: rgba(255,255,255,.065); --fill-2: rgba(255,255,255,.13); --line: rgba(255,255,255,.10); --head: rgba(5,5,7,.74); --violet: rgba(124,107,255,.24); --mint: rgba(79,227,176,.13); }
    @media (prefers-color-scheme: light) { :root { --bg: #FAFAFC; --panel: #FFF; --text: #0E0F14; --text-2: #5C6272; --text-3: #666C7B; --accent: #5B4BFF; --ring: rgba(91,75,255,.4); --soft: rgba(91,75,255,.10); --fill: rgba(16,17,23,.05); --fill-2: rgba(16,17,23,.10); --line: rgba(16,17,23,.09); --head: rgba(250,250,252,.78); --violet: rgba(124,107,255,.15); --mint: rgba(79,227,176,.12); } }
    * { box-sizing: border-box; margin: 0; -webkit-tap-highlight-color: transparent; }
    html { font: -apple-system-body; -webkit-text-size-adjust: 100%; background: var(--bg); }
    body { font-family: Onest, -apple-system, sans-serif; color: var(--text); min-height: 100vh; background: radial-gradient(260px 260px at 15% 0, var(--violet), transparent), radial-gradient(240px 220px at 90% 0, var(--mint), transparent); background-repeat: no-repeat; }
    a { color: inherit; text-decoration: none; }
    svg { width: 1.15rem; height: 1.15rem; flex: none; fill: none; stroke: var(--accent); stroke-width: 2; stroke-linecap: round; }

    header { position: sticky; top: 0; z-index: 2; padding: 12px 16px 10px; background: var(--head); -webkit-backdrop-filter: blur(20px) saturate(1.5); border-bottom: 1px solid var(--line); }
    .bar { display: flex; align-items: center; gap: 12px; min-height: 50px; padding: 0 18px; margin-bottom: 10px; border-radius: 25px; background: var(--panel); box-shadow: inset 0 0 0 1px var(--line), 0 6px 20px rgba(0,0,0,.12); }
    .bar span { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    nav { display: flex; gap: 4px; overflow-x: auto; margin: 0 -16px; padding: 0 16px; }
    nav::-webkit-scrollbar { display: none; }
    nav a { flex: none; display: flex; align-items: center; min-height: 44px; padding: 0 14px; border-radius: 22px; font-weight: 500; font-size: .88rem; color: var(--text-2); }
    nav a.on { font-weight: 600; color: var(--text); background: var(--soft); box-shadow: inset 0 0 0 1px var(--ring); }

    main { max-width: 780px; margin: 0 auto; padding: 12px 16px 36px; }
    .count { padding: 4px 0 6px; font-size: .76rem; color: var(--text-3); }
    .item { animation: rise .42s cubic-bezier(.2,.8,.2,1) backwards; animation-delay: calc(var(--i) * 28ms); }
    @keyframes rise { from { opacity: 0; transform: translateY(14px); } }
    .item { transition: transform .15s ease-out, opacity .15s ease-out; }
    .item:active { opacity: .65; transform: scale(.98); }
    .item > span, .text > span { display: block; }
    .title { font-weight: 700; line-height: 1.35; letter-spacing: -.012em; overflow-wrap: anywhere; }
    .note { font-size: .76rem; line-height: 1.4; color: var(--text-3); }
    .pic { position: relative; overflow: hidden; border-radius: 14px; background: var(--fill-2); }
    .pic img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; }
    .pic b { position: absolute; right: 7px; bottom: 7px; padding: 2px 6px; border-radius: 6px; background: rgba(0,0,0,.82); color: #fff; font-weight: 600; font-size: 11px; line-height: 15px; font-variant-numeric: tabular-nums; }

    .web .item { display: block; padding: 14px 0; }
    .web .item + .item, .news .item + .item { border-top: 1px solid var(--line); }
    .web .title { font-size: 1.1rem; }
    .item > .from { display: flex; align-items: center; gap: 10px; margin-bottom: 7px; font-size: .78rem; color: var(--text-2); }
    .from > span { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .from em { font-style: normal; color: var(--text-3); }
    .from i { position: relative; flex: none; width: 26px; height: 26px; display: grid; place-items: center; overflow: hidden; border-radius: 8px; font-style: normal; font-weight: 600; font-size: 12px; background: var(--fill-2); }
    .from img { position: absolute; left: 5px; top: 5px; width: 16px; height: 16px; border-radius: 4px; }
    .item > .snippet { margin-top: 5px; font-size: .88rem; line-height: 1.5; color: var(--text-2); overflow-wrap: anywhere; display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden; }
    mark { background: none; color: var(--text); font-weight: 600; }

    .images .list, .images .wait, .videos .list, .videos .wait { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 18px 12px; }
    .images .item, .videos .item { min-width: 0; }
    .images .pic { aspect-ratio: 4/3; }
    .videos .pic { aspect-ratio: 16/9; }
    .images .title { margin: 8px 2px 0; font-weight: 500; letter-spacing: 0; font-size: .76rem; color: var(--text-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .videos .item > .title { margin: 9px 2px 3px; font-size: .82rem; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
    .videos .note { margin: 0 2px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }

    .news .item { display: flex; gap: 14px; padding: 14px 0; }
    .news .text { flex: 1; min-width: 0; }
    .news .title { margin-top: 5px; font-size: .97rem; }
    .news .pic { flex: none; width: 104px; height: 78px; }

    .ghost { padding: 14px 0; }
    .ghost i { display: block; height: 14px; margin-top: 10px; border-radius: 7px; background: linear-gradient(90deg, var(--fill) 30%, var(--fill-2) 50%, var(--fill) 70%) 0 0/300% 100%; animation: shimmer 1.5s linear infinite; }
    .ghost i:nth-child(1) { width: 34%; }
    .ghost i:nth-child(2) { width: 72%; height: 20px; border-radius: 10px; }
    .images .ghost, .videos .ghost { padding: 0; }
    .images .ghost i:nth-child(1), .videos .ghost i:nth-child(1) { width: 100%; height: auto; aspect-ratio: 4/3; margin: 0; border-radius: 14px; }
    .images .ghost i:nth-child(2), .videos .ghost i:nth-child(2) { height: 13px; }
    .images .ghost i:nth-child(3), .videos .ghost i:nth-child(3) { display: none; }
    @keyframes shimmer { from { background-position: 100% 0; } to { background-position: 0 0; } }

    .notice { padding: 64px 8px 32px; text-align: center; animation: rise .42s cubic-bezier(.2,.8,.2,1); }
    .halo { width: 72px; height: 72px; margin: 0 auto 22px; display: grid; place-items: center; border-radius: 24px; background: var(--soft); }
    .halo svg { width: 28px; height: 28px; }
    h1 { font-size: 1.45rem; font-weight: 800; letter-spacing: -.02em; }
    .notice p { margin: 8px auto 0; max-width: 34ch; font-size: .88rem; line-height: 1.5; color: var(--text-2); overflow-wrap: anywhere; }
    .actions { display: flex; flex-wrap: wrap; justify-content: center; gap: 10px; margin-top: 22px; }
    .actions a, footer a { display: inline-flex; align-items: center; min-height: 44px; padding: 0 18px; border-radius: 22px; background: var(--fill-2); color: var(--text); font-size: .88rem; }
    .actions .main { color: #fff; font-weight: 600; background: linear-gradient(90deg, #6A58F5, #3F6FE8); }
    footer { margin-top: 20px; padding-top: 18px; display: flex; flex-wrap: wrap; align-items: center; justify-content: center; gap: 8px 14px; border-top: 1px solid var(--line); font-size: .85rem; color: var(--text-2); }

    @media (min-width: 820px) { header { padding-left: calc(50% - 374px); padding-right: calc(50% - 374px); } }
    .panel header { padding-top: 2px; }
    .panel nav a { padding: 0 12px; }
    .panel .images .list, .panel .images .wait, .panel .videos .list, .panel .videos .wait { grid-template-columns: repeat(auto-fill, minmax(124px, 1fr)); }
    @media (prefers-reduced-motion: reduce) { .item, .notice, .ghost i { animation: none; } .item:active { transform: none; } }
    """
}
