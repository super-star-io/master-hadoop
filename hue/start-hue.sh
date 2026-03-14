#!/bin/bash
# Hue startup script — migrates DB, creates admin user, then starts Gunicorn
set -e

HUE=/usr/share/hue/build/env/bin/hue

echo "=== Hue: running DB migrations... ==="
${HUE} migrate --noinput 2>&1 | tail -5

echo "=== Hue: creating admin user (admin / hadoop2024)... ==="
${HUE} shell << 'EOF'
from django.contrib.auth.models import User
u, created = User.objects.get_or_create(username='admin')
u.set_password('hadoop2024')
u.is_superuser = True
u.is_staff = True
u.save()
print('Admin user ready. Created:', created)
EOF

echo "=== Hue: starting Gunicorn on port 8888... ==="
exec ${HUE} rungunicornserver
