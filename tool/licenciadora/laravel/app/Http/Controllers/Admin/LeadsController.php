<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Support\Facades\DB;

class LeadsController extends Controller
{
    public function index()
    {
        return response()->json($this->rows());
    }

    public function export()
    {
        $columns = ['nome', 'email', 'whatsapp', 'origem', 'criado_em'];
        $csv = implode(',', $columns)."\n";
        foreach ($this->rows() as $row) {
            $csv .= implode(',', array_map(fn ($column) => self::csvField((string) $row[$column]), $columns))."\n";
        }
        return response($csv, 200, ['Content-Type' => 'text/csv; charset=utf-8',
            'Content-Disposition' => 'attachment; filename="leads-marketing.csv"',
            'Cache-Control' => 'no-store', 'X-Content-Type-Options' => 'nosniff']);
    }

    /** Os leads vêm de formulário público: neutraliza fórmulas de planilha. */
    private static function csvField(string $value): string
    {
        if (preg_match('/^[=+\-@\t\r]/', $value)) $value = "'".$value;
        return '"'.str_replace('"', '""', $value).'"';
    }

    private function rows(): array
    {
        return DB::table('leads_marketing')->orderByDesc('criado_em')->get()->map(function ($row) {
            $item = (array) $row;
            $item['id'] = (int) $item['id'];
            $item['criado_em'] = (new \DateTimeImmutable($item['criado_em'], new \DateTimeZone('UTC')))
                ->format('Y-m-d\TH:i:s.u\Z');
            return $item;
        })->all();
    }
}
