<?php
declare(strict_types=1);

/**
 * Wandelt einen Beitragstext mit BBCode sicher in HTML um.
 * Erst wird alles maskiert, danach werden nur bekannte Tags ersetzt.
 */
function bbcode(string $text): string
{
    $text = e(str_replace("\r\n", "\n", $text));

    // Code-Blöcke zuerst herausnehmen, damit darin nichts umgewandelt wird
    $codes = [];
    $text = preg_replace_callback('~\[code\](.*?)\[/code\]~is', function ($m) use (&$codes) {
        $codes[] = '<pre class="code"><code>' . trim($m[1], "\n") . '</code></pre>';
        return "\x00CODE" . (count($codes) - 1) . "\x00";
    }, $text);

    $simple = [
        '~\[b\](.*?)\[/b\]~is' => '<strong>$1</strong>',
        '~\[i\](.*?)\[/i\]~is' => '<em>$1</em>',
        '~\[u\](.*?)\[/u\]~is' => '<u>$1</u>',
        '~\[s\](.*?)\[/s\]~is' => '<s>$1</s>',
    ];
    foreach ($simple as $re => $rep) {
        $text = preg_replace($re, $rep, $text);
    }

    // Listen: [list][*]Punkt[*]Punkt[/list]
    $text = preg_replace_callback('~\[list\](.*?)\[/list\]\n?~is', function ($m) {
        $items = array_filter(array_map('trim', explode('[*]', $m[1])), fn($i) => $i !== '');
        return '<ul class="bb-list">' . implode('', array_map(fn($i) => '<li>' . $i . '</li>', $items)) . '</ul>';
    }, $text);

    // Zitate (verschachtelt bis zu 3 Ebenen)
    for ($i = 0; $i < 3; $i++) {
        $text = preg_replace('~\[quote=(?:&quot;)?([^\]]{1,40}?)(?:&quot;)?\](.*?)\[/quote\]~is',
            '<blockquote class="quote"><cite>$1 schrieb:</cite>$2</blockquote>', $text);
        $text = preg_replace('~\[quote\](.*?)\[/quote\]~is', '<blockquote class="quote">$1</blockquote>', $text);
    }

    // Links: nur http(s)
    $text = preg_replace_callback('~\[url=(https?://[^\]\s]+)\](.*?)\[/url\]~i', fn($m) =>
        '<a href="' . $m[1] . '" rel="nofollow ugc noopener" target="_blank">' . $m[2] . '</a>', $text);
    $text = preg_replace_callback('~\[url\](https?://[^\[\s]+)\[/url\]~i', fn($m) =>
        '<a href="' . $m[1] . '" rel="nofollow ugc noopener" target="_blank">' . $m[1] . '</a>', $text);
    $text = preg_replace_callback('~\[img\](https?://[^\[\s"]+)\[/img\]~i', fn($m) =>
        '<img src="' . $m[1] . '" alt="" loading="lazy" class="post-img">', $text);

    $text = nl2br($text, false);
    $text = preg_replace('~<br>\s*(<blockquote|</blockquote>|<pre)~', '$1', $text);

    return preg_replace_callback("~\x00CODE(\d+)\x00~", fn($m) => $codes[(int)$m[1]], $text);
}

/** Kurzer Klartext-Auszug (für Vorschauen). */
function excerpt(string $text, int $len = 140): string
{
    $plain = preg_replace('~\[/?[a-z]+(=[^\]]*)?\]~i', '', $text);
    $plain = trim(preg_replace('~\s+~', ' ', $plain));
    return mb_strlen($plain) > $len ? mb_substr($plain, 0, $len - 1) . '…' : $plain;
}
