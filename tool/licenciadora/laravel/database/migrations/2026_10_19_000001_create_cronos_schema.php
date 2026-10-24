<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        if (DB::connection()->getDriverName() !== 'mysql') {
            throw new RuntimeException('Cronos schema requires MySQL/MariaDB.');
        }
        $existing = DB::table('information_schema.tables')
            ->where('table_schema', DB::connection()->getDatabaseName())
            ->where('table_name', '!=', 'migrations')->pluck('table_name')->all();
        if ($existing !== []) {
            throw new RuntimeException('Cronos schema may only be installed in an empty database.');
        }
        $sql = file_get_contents(database_path('schema/cronos_mysql.sql'));
        if ($sql === false) throw new RuntimeException('Cronos schema file not found.');
        foreach (preg_split('/;\s*(?:\r?\n|$)/', $sql) as $statement) {
            if (trim($statement) !== '') DB::unprepared(trim($statement));
        }
    }

    public function down(): void
    {
        throw new RuntimeException('Destructive schema rollback is disabled; restore a tested backup.');
    }
};
