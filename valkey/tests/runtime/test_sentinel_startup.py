"""Run the rendered entrypoint against slow discovery, not assertions on shell text.

Requires Helm and Docker. Run: python3 -m unittest discover -s valkey/tests/runtime -v
Only nonce-owned test containers are created/removed; no Kubernetes context is used.
"""
import json
from pathlib import Path
import subprocess
import tempfile
import time
import unittest
import uuid

ROOT = Path(__file__).resolve().parents[3]
IMAGE = 'valkey/valkey:9.2.0@sha256:1c2b25b09f354c66fe994733acdf12fcfd4bdf6f3bd92b88a93a70378d884056'

CLI = '''#!/bin/sh
case "$MODE" in
  hung) sleep 30; exit 1 ;;
  slow) sleep 0.8; exit 1 ;;
  peer)
    case "$*" in
      *get-master-addr-by-name*) printf '%s\\n' 'deadline-valkey-2.deadline-valkey-headless.deadline.svc.cluster.local' 6379 ;;
      *) exit 1 ;;
    esac ;;
  orphan)
    case "$*" in
      *get-master-addr-by-name*) printf '%s\\n' 'deadline-valkey-2.deadline-valkey-headless.deadline.svc.cluster.local' 6379 ;;
      *'sentinel master'*) printf '%s\\n' flags master ;;
      *'sentinel replicas'*) exit 0 ;;
      *replicaof*)
        while [ "$1" != replicaof ]; do shift; done
        printf '%s:%s' "$2" "$3" > /sentinel-data/reconfigured ;;
      *'info replication'*) printf '%s\\n' role:slave master_host:outdated-node master_port:6379 ;;
      *) exit 1 ;;
    esac ;;
  replica)
    case "$*" in
      *'info replication'*) printf '%s\\n' role:slave master_host:deadline-valkey-2.deadline-valkey-headless.deadline.svc.cluster.local master_port:6379 ;;
      *) exit 1 ;;
    esac ;;
esac
'''


class SentinelStartupTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        inspected = subprocess.run(['docker', 'image', 'inspect', IMAGE], capture_output=True, timeout=20)
        if inspected.returncode:
            subprocess.run(['docker', 'pull', IMAGE], check=True, timeout=180)

    def run_startup(self, mode, budget=2, observe_seconds=0):
        manifest = subprocess.check_output([
            'helm', 'template', 'deadline', str(ROOT / 'valkey'), '--namespace', 'deadline',
            '--set', 'replica.enabled=true', '--set', 'replica.replicas=3',
            '--set', 'persistence.enabled=true', '--set', 'persistence.size=1Gi',
            '--set', 'sentinel.enabled=true', '--set', 'sentinel.existingSecret=deadline-auth',
            '--set', f'sentinel.startupTimeoutSeconds={budget}',
            '--set', 'sentinel.orphanCheckSeconds=1',
            '--show-only', 'templates/sentinel-configmap.yaml',
        ], text=True, timeout=30)
        lines = manifest.splitlines()
        start = lines.index('  sentinel-start.sh: |-') + 1
        script = []
        for line in lines[start:]:
            if line and not line.startswith('    '):
                break
            script.append(line[4:] if line else '')
        self.assertTrue(script[0].startswith('#!/bin/sh'))
        name = 'sentinel-deadline-test-' + uuid.uuid4().hex[:14]
        owner = uuid.uuid4().hex
        with tempfile.TemporaryDirectory(prefix='sentinel-deadline-fixture-') as directory:
            fixture = Path(directory)
            (fixture / 'bin').mkdir()
            (fixture / 'sentinel-start.sh').write_text('\n'.join(script) + '\n')
            (fixture / 'password').write_text('local-test-fixture-not-a-production-secret')
            (fixture / 'bin/valkey-cli').write_text(CLI)
            (fixture / 'bin/valkey-sentinel').write_text(
                '#!/bin/sh\ngrep "^sentinel monitor " "$1"\n'
                + (f'sleep {observe_seconds}\ncat /sentinel-data/reconfigured\n' if observe_seconds else '')
            )
            for p in (fixture / 'bin').iterdir():
                p.chmod(0o755)
            args = [
                'docker', 'run', '--rm', '--name', name, '--label', 'deadline-test-owner=' + owner,
                '--network', 'none', '--entrypoint', 'sh',
                '--mount', f'type=bind,src={fixture},dst=/fixture,readonly',
                '--mount', f'type=bind,src={fixture / "password"},dst=/sentinel-auth/password,readonly',
                '--tmpfs', '/sentinel-data', '-e', 'POD_NAME=deadline-valkey-sentinel-0',
                '-e', 'MODE=' + mode, IMAGE, '-c',
                'export PATH=/fixture/bin:$PATH; exec sh /fixture/sentinel-start.sh',
            ]
            started = time.monotonic()
            try:
                try:
                    result = subprocess.run(args, text=True, capture_output=True, timeout=budget + observe_seconds + 3)
                except subprocess.TimeoutExpired:
                    self.fail(f'bootstrap exceeded {budget}s discovery deadline plus 3s container/clock headroom')
                elapsed = time.monotonic() - started
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertLess(elapsed, budget + observe_seconds + 2, 'Network calls must consume the discovery budget')
                return result.stdout.strip(), elapsed
            finally:
                inspect = subprocess.run(['docker', 'inspect', name], text=True, capture_output=True, timeout=15)
                if inspect.returncode == 0:
                    obj = json.loads(inspect.stdout)[0]
                    self.assertEqual(obj['Config']['Labels']['deadline-test-owner'], owner)
                    subprocess.run(['docker', 'rm', '-f', obj['Id']], check=True, capture_output=True, timeout=20)

    def test_unresponsive_peer_cannot_outlive_discovery_deadline(self):
        monitor, _ = self.run_startup('hung')
        self.assertIn('sentinel monitor mymaster deadline-valkey-0.', monitor)

    def test_slow_peer_and_nodes_share_one_discovery_budget(self):
        monitor, elapsed = self.run_startup('slow')
        self.assertIn('sentinel monitor mymaster deadline-valkey-0.', monitor)
        self.assertGreater(elapsed, 0.7, 'Must actually try discovery, not immediately assume pod-0')

    def test_existing_peer_master_is_not_replaced_with_pod_zero(self):
        monitor, _ = self.run_startup('peer')
        self.assertIn('sentinel monitor mymaster deadline-valkey-2.', monitor)

    def test_replica_master_record_is_used_when_sentinels_do_not_answer(self):
        monitor, _ = self.run_startup('replica')
        self.assertIn('sentinel monitor mymaster deadline-valkey-2.', monitor)

    def test_orphan_replica_repair_continues_after_bootstrap_deadline(self):
        monitor, _ = self.run_startup('orphan', budget=1, observe_seconds=3)
        self.assertIn('deadline-valkey-2.deadline-valkey-headless.deadline.svc.cluster.local:6379', monitor)

    def test_zero_discovery_budget_bootstraps_without_network_wait(self):
        monitor, _ = self.run_startup('hung', budget=0)
        self.assertIn('sentinel monitor mymaster deadline-valkey-0.', monitor)


if __name__ == '__main__':
    unittest.main()
