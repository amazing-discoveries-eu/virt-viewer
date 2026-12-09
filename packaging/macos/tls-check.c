#include <gio/gio.h>
#include <gnutls/gnutls.h>
#include <stdio.h>

int main(void)
{
    gnutls_certificate_credentials_t credentials;
    GTlsBackend *backend = g_tls_backend_get_default();
    int count;

    if (g_tls_backend_get_default_database(backend) == NULL) {
        fprintf(stderr, "GIO has no system TLS trust database\n");
        return 1;
    }
    if (gnutls_certificate_allocate_credentials(&credentials) < 0)
        return 1;
    count = gnutls_certificate_set_x509_system_trust(credentials);
    gnutls_certificate_free_credentials(credentials);
    if (count <= 0) {
        fprintf(stderr, "GnuTLS has no system trust certificates: %d\n", count);
        return 1;
    }
    return 0;
}
