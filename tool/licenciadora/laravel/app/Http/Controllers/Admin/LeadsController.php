<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Support\Facades\DB;

class LeadsController extends Controller
{
    public function index()
    {
        $rows = DB::table('leads_marketing')->orderByDesc('criado_em')->get()->map(function ($row) {
            $item = (array) $row;
            $item['id'] = (int) $item['id'];
            $item['criado_em'] = (new \DateTimeImmutable($item['criado_em'], new \DateTimeZone('UTC')))
                ->format('Y-m-d\TH:i:s.u\Z');
            return $item;
        });
        return response()->json($rows);
    }
}
