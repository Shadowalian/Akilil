#!/bin/sh
set -e
cd /var/www/html

rm -f /tmp/akilil-ready
mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views storage/logs storage/app bootstrap/cache

# PHP runs as www-data; the key file on the host stays private to root.
if [ -f /run/akilil/firebase.json ]; then
  install -o www-data -g www-data -m 400 /run/akilil/firebase.json /var/lib/akilil/firebase.json
fi

# Queue and scheduler: the app service has already prepared everything.
# They run as www-data so the log and cache files stay writable for the site.
if [ "${AKILIL_ROLE:-web}" = "worker" ]; then
  exec setpriv --reuid=www-data --regid=www-data --init-groups "$@"
fi

# Install PHP deps if missing (first boot after upload without vendor)
if [ ! -f vendor/autoload.php ]; then
  echo "Running composer install..."
  composer install --no-dev --prefer-dist --optimize-autoloader --no-interaction
fi

if [ -n "$DB_HOST" ]; then
  echo "Waiting for database..."
  i=0
  while [ $i -lt 60 ]; do
    if php -r "try { new PDO('mysql:host='.getenv('DB_HOST').';port='.(getenv('DB_PORT')?:3306).';dbname='.getenv('DB_DATABASE'), getenv('DB_USERNAME'), getenv('DB_PASSWORD')); exit(0);} catch (Throwable \$e) { exit(1);}"; then
      echo "Database is up"
      break
    fi
    i=$((i+1))
    sleep 2
  done
  [ $i -lt 60 ] || { echo "The database did not answer. Check DB_PASSWORD in deploy/.env."; exit 1; }
fi

php artisan config:clear || true
php artisan migrate --force
# Reference data (pillars, roles, gifts, languages) is safe everywhere. The
# demo accounts below are for QA servers only and never run in production.
php artisan db:seed --force || true
php artisan storage:link || true
php artisan filament:assets || true

# Demo client + professional with shared credentials, for QA servers only.
if [ "${AKILIL_SEED_DEMO:-0}" = "1" ] && [ "${APP_ENV:-production}" != "production" ]; then
php -r "
require 'vendor/autoload.php';
\$app = require 'bootstrap/app.php';
\$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

\$client = App\Models\User::updateOrCreate(
  ['email' => 'demo@akilil.app'],
  ['name' => 'Demo User', 'password' => Illuminate\Support\Facades\Hash::make('CandyPass1'), 'role' => 'user', 'email_verified_at' => now()]
);
App\Models\Wallet::firstOrCreate(['user_id' => \$client->id], ['currency' => 'USD', 'balance_cents' => 5000]);
echo \"demo user {\$client->id}\n\";

\$pro = App\Models\User::updateOrCreate(
  ['email' => 'pro@akilil.app'],
  ['name' => 'Demo Pro', 'password' => Illuminate\Support\Facades\Hash::make('CandyPass1'), 'role' => 'professional', 'email_verified_at' => now()]
);
App\Models\Wallet::firstOrCreate(['user_id' => \$pro->id], ['currency' => 'USD', 'balance_cents' => 0]);
\$catId = App\Models\Category::where('is_active', true)->orderBy('sort_order')->value('id');
\$profile = \$pro->professionalProfile()->updateOrCreate(
  ['user_id' => \$pro->id],
  [
    'category_id' => \$catId,
    'bio' => 'Seeded demo professional for Akilil.',
    'verification_status' => 'approved',
    'badge_active' => true,
    'badge_issued_at' => now(),
    'hourly_rate_cents' => 5000,
    'currency' => 'USD',
    'session_duration_minutes' => 45,
    'is_accepting_clients' => true,
  ]
);
\$hasUpcoming = App\Models\Appointment::where('professional_user_id', \$pro->id)
  ->where('scheduled_at', '>=', now()->subHour())
  ->whereIn('status', ['pending', 'confirmed'])
  ->exists();
if (!\$hasUpcoming) {
  App\Models\Appointment::create([
    'user_id' => \$client->id,
    'professional_user_id' => \$pro->id,
    'professional_profile_id' => \$profile->id,
    'scheduled_at' => now()->addMinutes(10),
    'user_timezone' => 'UTC',
    'professional_timezone' => 'UTC',
    'duration_minutes' => 45,
    'session_type' => 'video',
    'status' => 'confirmed',
    'price_cents' => 5000,
    'currency' => 'USD',
    'confirmed_at' => now(),
  ]);
}
echo \"demo pro {\$pro->id} profile {\$profile->id}\n\";
" || true
fi

php artisan config:cache
php artisan route:cache
php artisan view:cache

# The commands above ran as root. Hand what they wrote to the web user, or
# the first error could not even be logged.
chown -R www-data:www-data storage bootstrap/cache || true
chmod -R ug+rwX storage bootstrap/cache || true
touch /tmp/akilil-ready

exec docker-php-entrypoint "$@"
