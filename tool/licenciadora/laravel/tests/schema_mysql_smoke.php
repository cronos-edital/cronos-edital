<?php
/** Execute against a disposable MySQL schema, never against production. */
require dirname(__DIR__).'/vendor/autoload.php';
$app = require dirname(__DIR__).'/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

use App\Services\LegacyAuth;
use App\Services\LicenseIssuer;
use App\Services\FreeQuota;
use Illuminate\Support\Facades\DB;

if (DB::connection()->getDriverName() !== 'mysql' || env('SCHEMA_SMOKE_DISPOSABLE') !== 'yes'
    || config('database.connections.mysql.database') !== 'cronos_test'
    || ! in_array(config('database.connections.mysql.host'), ['127.0.0.1', 'localhost'], true)) {
    throw new RuntimeException('Refusing non-disposable local MySQL database.');
}
if (DB::table('usuarios')->count() !== 0) {
    throw new RuntimeException('Refusing populated MySQL database.');
}
$seed = str_repeat("\x01", 32);
$public = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
$issuer = new LicenseIssuer(strtr(base64_encode($seed), '+/', '-_'), strtr(base64_encode($public), '+/', '-_'));
$auth = new LegacyAuth();
DB::table('usuarios')->insert(['id'=>1,'nome'=>'Teste','email'=>'smoke@example.com',
    'senha_hash'=>LegacyAuth::passwordHash('senha-de-teste','salt'), 'senha_salt'=>'salt',
    'papel'=>'USUARIO','plano_dias'=>30,'criado_em'=>gmdate('Y-m-d H:i:s.u')]);
function check(bool $condition, string $message): void {
    if (! $condition) throw new RuntimeException($message);
}
check($auth->authenticate('smoke@example.com','senha-de-teste')['id'] === 1, 'legacy login');
$token=$auth->createSession(1,12);
check($auth->currentUser($token)['id'] === 1, 'legacy session');
check($issuer->register(1,'ABCDEFGHIJKLMNOPQRSTUV')[0] === 201, 'device registration');
$license=$issuer->issue(1);
check($issuer->myLicense(1)['codigo'] === $license['codigo'], 'license persistence');
$quota = new FreeQuota();
foreach (['one','two','three'] as $name) check($quota->consume('device-one', $name)[0] === 200, 'quota allowed');
check($quota->consume('device-one', 'four')[0] === 403, 'quota denied');
check($quota->consume('device-one', 'one')[0] === 200, 'quota idempotency');
check(DB::table('uso_premium_gratuito')->count() === 3, 'quota count');
check(DB::table('licencas')->count() === 1, 'license count');
$schema=DB::select('SELECT table_name FROM information_schema.tables WHERE table_schema=DATABASE()');
$names=array_column($schema,'TABLE_NAME');
$businessTables=array_diff($names,['migrations']);
if (count($businessTables)!==10) throw new RuntimeException('Expected 10 Cronos tables; found '.count($businessTables));
$keys=DB::select('SELECT constraint_name FROM information_schema.referential_constraints WHERE constraint_schema=DATABASE()');
if (count($keys)!==7) throw new RuntimeException('Expected 7 foreign keys; found '.count($keys));
$required=['usuarios'=>['email','papel','senha_hash','senha_salt'],
    'dispositivos'=>['usuario_id','device_hash','liberado'],
    'licencas'=>['codigo','dispositivo_id','valido_ate'],
    'sessoes'=>['token_hash','usuario_id','expira_em'],
    'uso_premium_gratuito'=>['device_code','mes_referencia','edital_id']];
foreach ($required as $table=>$columns) {
    $present=array_column(DB::select('SELECT column_name FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name=?',[$table]),'COLUMN_NAME');
    foreach ($columns as $column) check(in_array($column,$present,true),"Missing $table.$column");
}
print "MYSQL_SCHEMA_SMOKE_OK tables=10 foreign_keys=7 user=1 license=1 quota=3\n";
