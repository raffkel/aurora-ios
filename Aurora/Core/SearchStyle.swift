/// Вид страницы поиска: те же цвета и шрифт, что у программы. Размеры в rem следуют за размером текста в «Настройках».
enum SearchStyle {
    static let fonts = ["Onest-Regular", "Onest-Medium", "Onest-SemiBold", "Onest-Bold", "Onest-ExtraBold"]

    static let css = """
    @font-face { font-family: Onest; font-weight: 400; src: url(aurora://search/Onest-Regular.ttf); }
    @font-face { font-family: Onest; font-weight: 500; src: url(aurora://search/Onest-Medium.ttf); }
    @font-face { font-family: Onest; font-weight: 600; src: url(aurora://search/Onest-SemiBold.ttf); }
    @font-face { font-family: Onest; font-weight: 700; src: url(aurora://search/Onest-Bold.ttf); }
    @font-face { font-family: Onest; font-weight: 800; src: url(aurora://search/Onest-ExtraBold.ttf); }
    :root { --bg: #07050F; --panel: #120E22; --card: linear-gradient(180deg, rgba(38,30,66,.62), rgba(22,17,40,.62)); --text: #F5F2FD; --text-2: #B7AFCF; --text-3: #9289AE; --accent: #8B5CFF; --link: #C0AAFF; --ring: rgba(139,92,255,.62); --soft: rgba(139,92,255,.20); --glow: rgba(124,66,255,.42); --fill: rgba(168,146,255,.05); --fill-2: rgba(168,146,255,.11); --line: rgba(168,146,255,.13); --line-2: rgba(168,146,255,.22); --hairline: inset 0 1px 0 rgba(200,184,255,.06); --head: rgba(7,5,15,.78); --violet: rgba(124,66,255,.30); --mint: rgba(62,123,255,.16); --button: linear-gradient(180deg, #7442F5, #5A28DB); }
    @media (prefers-color-scheme: light) { :root { --bg: #F8F6FD; --panel: #FFF; --card: linear-gradient(180deg, #FFFFFF, #FCFBFF); --text: #0E0F14; --text-2: #5C6272; --text-3: #666C7B; --accent: #6D3BF0; --link: #5A2FD0; --ring: rgba(109,59,240,.45); --soft: rgba(109,59,240,.10); --glow: rgba(109,59,240,.20); --fill: rgba(16,17,23,.035); --fill-2: rgba(16,17,23,.07); --line: rgba(16,17,23,.075); --line-2: rgba(16,17,23,.10); --hairline: inset 0 1px 0 rgba(255,255,255,.9); --head: rgba(248,246,253,.82); --violet: rgba(109,59,240,.14); --mint: rgba(62,123,255,.10); } }
    * { box-sizing: border-box; margin: 0; -webkit-tap-highlight-color: transparent; }
    html { font: -apple-system-body; -webkit-text-size-adjust: 100%; background: var(--bg); }
    body { font-family: Onest, -apple-system, sans-serif; color: var(--text); min-height: 100vh; background: radial-gradient(260px 260px at 15% 0, var(--violet), transparent), radial-gradient(240px 220px at 90% 0, var(--mint), transparent); background-repeat: no-repeat; }
    a { color: inherit; text-decoration: none; }
    svg { width: 1.15rem; height: 1.15rem; flex: none; fill: none; stroke: var(--accent); stroke-width: 2; stroke-linecap: round; }

    body > header { position: sticky; top: 0; z-index: 2; padding: 12px 16px 10px; background: var(--head); -webkit-backdrop-filter: blur(20px) saturate(1.5); border-bottom: 1px solid var(--line); }
    .bar { display: flex; align-items: center; gap: 12px; min-height: 50px; padding: 0 18px; margin-bottom: 10px; border-radius: 25px; background: var(--panel); box-shadow: inset 0 0 0 1px var(--line), 0 6px 20px rgba(0,0,0,.12); }
    .bar span { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    nav { display: flex; gap: 4px; overflow-x: auto; margin: 0 -16px; padding: 0 16px; }
    nav::-webkit-scrollbar { display: none; }
    nav { gap: 8px; }
    nav a { flex: none; display: flex; align-items: center; gap: 7px; min-height: 44px; padding: 0 15px; border-radius: 22px; font-weight: 500; font-size: .88rem; color: var(--text-2); background: var(--fill); box-shadow: inset 0 0 0 1px var(--line); transition: transform .15s ease-out; }
    nav a svg { width: 16px; height: 16px; stroke: currentColor; stroke-width: 1.8; stroke-linejoin: round; }
    nav a:active { transform: scale(.96); }
    nav a.on { font-weight: 700; color: #fff; background: var(--button); box-shadow: inset 0 0 0 1px rgba(190,160,255,.55), 0 0 18px -4px var(--glow); }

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

    .web .item, .news .item { display: block; padding: 13px 18px 14px; border-radius: 20px; background: var(--card); box-shadow: inset 0 0 0 1px var(--line), var(--hairline); }
    .web .item + .item, .news .item + .item { margin-top: 10px; }
    .web .title { font-size: 1.05rem; font-weight: 600; color: var(--link); }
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
    .images .by { margin: 2px 2px 0; font-size: .7rem; color: var(--text-3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .images .title { margin: 8px 2px 0; font-weight: 500; letter-spacing: 0; font-size: .76rem; color: var(--text-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .videos .item > .title { margin: 9px 2px 3px; font-size: .82rem; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
    .videos .note { margin: 0 2px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }

    .news .item { display: flex; gap: 14px; }
    .news .text { flex: 1; min-width: 0; }
    .news .title { margin-top: 5px; font-size: .97rem; }
    .news .pic { flex: none; width: 104px; height: 78px; }

    .answer { position: relative; margin: 4px 0 16px; padding: 20px 20px 18px; overflow: hidden; border-radius: 24px; background: radial-gradient(80% 60% at 100% 0, var(--soft), transparent), var(--panel); box-shadow: inset 0 0 0 1px var(--line-2), var(--hairline), 0 8px 24px -12px rgba(0,0,0,.6); animation: rise .42s cubic-bezier(.2,.8,.2,1) backwards; }
    .answer header { display: flex; align-items: flex-start; gap: 14px; }
    .answer header > div { flex: 1; min-width: 0; }
    .answer h2 { font-size: 1.4rem; font-weight: 700; line-height: 1.2; letter-spacing: -.015em; overflow-wrap: anywhere; text-wrap: balance; }
    .answer .subtitle { margin-top: 6px; font-size: .88rem; line-height: 1.4; color: var(--text-2); text-wrap: pretty; }
    .answer .pic { flex: none; width: 84px; height: 84px; border-radius: 20px; background: #fff; box-shadow: 0 0 0 1.5px var(--ring), 8px -6px 28px 2px var(--glow); }
    .answer .pic img { object-fit: contain; }
    .answer .text { margin-top: 14px; font-size: .92rem; line-height: 1.5; text-wrap: pretty; overflow-wrap: anywhere; -webkit-user-select: text; }
    .answer .source { margin-top: 12px; display: inline-flex; align-items: center; gap: 8px; min-height: 44px; font-size: .84rem; font-weight: 500; color: var(--link); }
    .answer .source i { width: 22px; height: 22px; display: grid; place-items: center; border-radius: 6px; font: 700 12px/1 Georgia, serif; font-style: normal; color: #111; background: #fff; }
    .answer h3 { margin-top: 8px; font-size: .88rem; font-weight: 600; }
    .related { margin-top: 10px; display: flex; flex-wrap: wrap; gap: 8px; }
    .related a { display: inline-flex; align-items: center; min-height: 36px; padding: 6px 14px; border-radius: 18px; font-size: .8rem; font-weight: 500; line-height: 1.35; background: var(--fill-2); box-shadow: inset 0 0 0 1px var(--line); transition: transform .15s ease-out; }
    .related a:active { transform: scale(.96); }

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
    .actions .main { color: #fff; font-weight: 600; background: var(--button); }
    footer { margin-top: 20px; padding-top: 18px; display: flex; flex-wrap: wrap; align-items: center; justify-content: center; gap: 8px 14px; border-top: 1px solid var(--line); font-size: .85rem; color: var(--text-2); }

    @media (min-width: 820px) { body > header { padding-left: calc(50% - 374px); padding-right: calc(50% - 374px); } }
    .panel > header { padding-top: 2px; }
    .panel nav a { padding: 0 12px; }
    .panel .images .list, .panel .images .wait, .panel .videos .list, .panel .videos .wait { grid-template-columns: repeat(auto-fill, minmax(124px, 1fr)); }
    .panel nav a svg { display: none; }
    main.web:has(> .ai) { display: flex; flex-direction: column; }
    main.web:has(> .ai) > .answer { order: -2; }
    main.web:has(> .ai) > .ai { order: -1; }
    .ai { margin: 0 0 16px; padding: 16px 18px 14px; border-radius: 20px; background: radial-gradient(70% 80% at 0 0, var(--soft), transparent), var(--panel); box-shadow: inset 0 0 0 1px var(--line-2), var(--hairline); animation: rise .42s cubic-bezier(.2,.8,.2,1) backwards; }
    .ai h2 { display: flex; align-items: center; gap: 8px; font-size: .78rem; font-weight: 600; letter-spacing: .05em; text-transform: uppercase; color: var(--text-2); }
    .ai h2 i { width: 9px; height: 9px; border-radius: 50%; background: linear-gradient(135deg, #A55CFF, #3E7BFF 60%, #4FE3B0); box-shadow: 0 0 10px var(--glow); }
    .ai .think { margin-top: 10px; font-size: .92rem; color: var(--text-3); animation: breathe 1.4s ease-in-out infinite alternate; }
    @keyframes breathe { from { opacity: .45; } to { opacity: 1; } }
    .ai .draft { margin-top: 10px; font-size: .95rem; line-height: 1.55; white-space: pre-wrap; overflow-wrap: anywhere; }
    .ai .draft:empty { display: none; }
    .ai .final { margin-top: 10px; font-size: .95rem; line-height: 1.55; overflow-wrap: anywhere; -webkit-user-select: text; text-wrap: pretty; }
    .ai .final p + p, .ai .final ul + p, .ai .final p + ul { margin-top: 8px; }
    .ai .final ul { padding-left: 20px; }
    .ai .final li + li { margin-top: 4px; }
    .ai .final b { font-weight: 600; }
    .ai .final code { font-size: .88em; padding: 1px 5px; border-radius: 6px; background: var(--fill-2); }
    .ai sup a { display: inline-block; min-width: 18px; margin-left: 2px; padding: 0 4px; border-radius: 6px; font-size: .7rem; font-weight: 600; line-height: 1.5; text-align: center; color: var(--link); background: var(--fill-2); }
    .ai .by, .ai .fail { margin-top: 10px; font-size: .8rem; color: var(--text-3); }
    @media (prefers-reduced-motion: reduce) { .ai, .ai .think { animation: none; } }
    @media (prefers-reduced-motion: reduce) { .item, .notice, .answer, .ghost i { animation: none; } nav a:active, .related a:active { transform: none; } .item:active { transform: none; } }
    """
}
