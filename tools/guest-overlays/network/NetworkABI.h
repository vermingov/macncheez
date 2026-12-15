// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
typedef _Bool bool;
typedef unsigned long size_t;
typedef long long int64_t;
typedef unsigned long long uint64_t;
#define PLUS_ONE __attribute__((ns_returns_retained))
#define INLINE_BLOCK __attribute__((noescape))
#pragma clang assume_nonnull begin
typedef NSObject *nw_protocol_definition_t;
typedef NSObject *nw_protocol_options_t;
typedef NSObject *nw_protocol_metadata_t;
typedef NSObject *nw_framer_t;
bool nw_protocol_definition_is_equal(NSObject *, NSObject *);
nw_protocol_definition_t nw_framer_create_definition(const char *, unsigned, unsigned (^)(nw_framer_t)) PLUS_ONE;
nw_protocol_options_t nw_framer_create_options(nw_protocol_definition_t) PLUS_ONE;
nw_protocol_options_t nw_framer_copy_options(nw_framer_t) PLUS_ONE;
nw_protocol_metadata_t nw_framer_message_create(nw_framer_t) PLUS_ONE;
nw_protocol_metadata_t nw_framer_protocol_create_message(nw_protocol_definition_t) PLUS_ONE;
void nw_framer_set_input_handler(nw_framer_t, size_t (^)(nw_framer_t));
void nw_framer_set_output_handler(nw_framer_t, void (^)(nw_framer_t, nw_protocol_metadata_t, size_t, bool));
void nw_framer_set_stop_handler(nw_framer_t, bool (^)(nw_framer_t));
void nw_framer_set_wakeup_handler(nw_framer_t, void (^)(nw_framer_t));
void nw_framer_set_cleanup_handler(nw_framer_t, void (^)(nw_framer_t));
void nw_framer_mark_ready(nw_framer_t);
void nw_framer_mark_failed_with_error(nw_framer_t, int);
bool nw_framer_prepend_application_protocol(nw_framer_t, nw_protocol_options_t);
void nw_framer_pass_through_input(nw_framer_t);
void nw_framer_pass_through_output(nw_framer_t);
void nw_framer_schedule_wakeup(nw_framer_t, uint64_t);
bool nw_framer_write_output_no_copy(nw_framer_t, size_t);
void nw_framer_write_output(nw_framer_t, const unsigned char *, size_t);
bool nw_framer_parse_input(nw_framer_t, size_t, size_t, unsigned char *_Nullable,
                           INLINE_BLOCK size_t (^)(unsigned char *_Nullable, size_t, bool));
void darling_framer_failed(nw_framer_t, int, int);
void darling_store_option(NSObject *, const char *, id _Nullable);
id _Nullable darling_get_option(NSObject *, const char *);
#pragma clang assume_nonnull end
