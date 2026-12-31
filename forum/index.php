<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';
require __DIR__ . '/app/controllers/forum.php';
require __DIR__ . '/app/controllers/account.php';
require __DIR__ . '/app/controllers/acp.php';
require __DIR__ . '/app/controllers/messages.php';
require __DIR__ . '/app/controllers/api.php';
require __DIR__ . '/app/controllers/api_spiel.php';
require __DIR__ . '/app/neuerungen.php';
require __DIR__ . '/app/controllers/early.php';

register_shutdown_function('news_tick');

$routes = [
    'home' => 'page_home',
    'forum' => 'page_forum',
    'thread' => 'page_thread',
    'newthread' => 'page_new_thread',
    'reply' => 'action_reply',
    'editpost' => 'page_edit_post',
    'deletepost' => 'action_delete_post',
    'approvepost' => 'action_approve_post',
    'modthread' => 'action_mod_thread',
    'members' => 'page_members',
    'profile' => 'page_profile',
    'newposts' => 'page_new_posts',
    'search' => 'page_search',
    'login' => 'page_login',
    'logout' => 'action_logout',
    'register' => 'page_register',
    'activate' => 'page_activate',
    'settings' => 'page_user_settings',
    'avatar' => 'page_avatar',
    'postimage' => 'page_post_image',
    'messages' => 'page_messages',
    'message' => 'page_message',
    'newmessage' => 'page_new_message',
    'avatarupload' => 'action_avatar_upload',
    'acp' => 'page_acp',
    'api' => 'page_api',
    'patreon' => 'page_patreon',
    'early_download' => 'page_early_download',
];

$page = (string)($_GET['p'] ?? 'home');
$handler = $routes[$page] ?? null;
if ($handler === null) {
    not_found();
}
$handler();
