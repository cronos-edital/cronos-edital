<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\DeviceNotifications;
use Illuminate\Http\Request;

class DeviceNotificationController extends Controller
{
    public function __construct(private readonly DeviceNotifications $notifications) {}

    private function bearer(Request $request): ?string
    {
        return preg_match('/^Bearer (\S+)$/D', $request->header('Authorization', ''), $match)
            ? $match[1] : null;
    }

    public function index(Request $request)
    {
        [$status, $data] = $this->notifications->list($this->bearer($request), $request->header('X-Device-Code'));
        return response()->json($data, $status);
    }

    public function read(Request $request, int $id)
    {
        [$status, $data] = $this->notifications->markRead($id, $this->bearer($request), $request->header('X-Device-Code'));
        return response()->json($data, $status);
    }
}
