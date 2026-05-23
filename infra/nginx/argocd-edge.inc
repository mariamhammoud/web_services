# Included by wordpress-edge.conf (listen 443 and 8443).
    server_name argocd.wp.cloud-ip.cc;

    ssl_certificate /tmp/argocd-tls/fullchain.pem;
    ssl_certificate_key /tmp/argocd-tls/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;

    client_max_body_size 64M;

    # Single CSP at the edge (Argo UI requires unsafe-eval). Hide backend header to avoid duplicates.
    proxy_hide_header Content-Security-Policy;
    add_header Content-Security-Policy "default-src 'self'; script-src 'self' 'unsafe-eval' 'unsafe-inline' blob:; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' https: wss:; frame-ancestors 'self';" always;

    location / {
        # TLS terminates here; Argo serves plain HTTP on NodePort 30080 (server.insecure).
        proxy_pass http://192.168.100.20:30080;

        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-Host $host;
        proxy_set_header X-Forwarded-Port $server_port;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_buffering off;
        proxy_read_timeout 3600s;
    }
