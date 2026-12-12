.PHONY: up down status play tenant kubeconfig shell logs isolation

up:
	./scripts/up.sh

down:
	./scripts/down.sh

status:
	./scripts/status.sh

play:
	./scripts/play.sh

tenant:
	./scripts/tenant-create.sh $(NAME)

kubeconfig:
	./scripts/tenant-kubeconfig.sh $(NAME)

shell:
	./scripts/tenant-shell.sh $(NAME)

logs:
	./scripts/logs.sh

isolation:
	./scripts/test-isolation.sh
