/* Minimal stand-in for libtheoradec.so.1.
   Dungeon Primetime never plays video (LOVE's video module is disabled), but liblove
   links against libtheoradec, and distro builds of it pull in cairo. These stubs let
   liblove load without that dependency. Every call reports failure. */
#include <stddef.h>
#define TH_EFAULT (-1)
void th_comment_clear(void *tc) { (void)tc; }
void th_comment_init(void *tc) { (void)tc; }
void th_info_init(void *info) { (void)info; }
void th_info_clear(void *info) { (void)info; }
void th_setup_free(void *setup) { (void)setup; }
void *th_decode_alloc(const void *info, const void *setup) { (void)info; (void)setup; return NULL; }
void th_decode_free(void *dec) { (void)dec; }
int th_decode_ctl(void *dec, int req, void *buf, size_t sz) { (void)dec; (void)req; (void)buf; (void)sz; return TH_EFAULT; }
int th_decode_headerin(void *info, void *tc, void **setup, void *op) { (void)info; (void)tc; (void)setup; (void)op; return TH_EFAULT; }
int th_decode_packetin(void *dec, const void *op, long long *granpos) { (void)dec; (void)op; (void)granpos; return TH_EFAULT; }
int th_decode_ycbcr_out(void *dec, void *ycbcr) { (void)dec; (void)ycbcr; return TH_EFAULT; }
double th_granule_time(void *enc, long long granpos) { (void)enc; (void)granpos; return -1.0; }
