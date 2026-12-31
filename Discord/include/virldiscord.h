#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct VirlDiscord VirlDiscord;
typedef struct VirlDiscordCleaner VirlDiscordCleaner;

typedef struct {
    int32_t kind;
    int32_t socket;
    uint64_t user;
    uint32_t lost;
    const uint8_t *data;
    size_t length;
} VirlDiscordAction;

VirlDiscord *virl_discord_new(const uint8_t *token, size_t length);
void virl_discord_free(VirlDiscord *client);
void virl_discord_tick(VirlDiscord *client, uint64_t now);
void virl_discord_join(VirlDiscord *client, uint64_t server, uint64_t channel);
void virl_discord_leave(VirlDiscord *client);
void virl_discord_set_quiet(VirlDiscord *client, bool muted, bool deafened);
void virl_discord_network_changed(VirlDiscord *client);
void virl_discord_opened(VirlDiscord *client, int32_t socket);
void virl_discord_closed(VirlDiscord *client, int32_t socket, int32_t code);
void virl_discord_text(VirlDiscord *client, int32_t socket, const uint8_t *data, size_t length);
void virl_discord_binary(VirlDiscord *client, const uint8_t *data, size_t length);
void virl_discord_udp(VirlDiscord *client, const uint8_t *data, size_t length);
void virl_discord_send(VirlDiscord *client, const uint8_t *opus, size_t length);
bool virl_discord_next(VirlDiscord *client, VirlDiscordAction *action);

VirlDiscordCleaner *virl_discord_clean_new(bool strong);
void virl_discord_clean_free(VirlDiscordCleaner *cleaner);
bool virl_discord_clean(VirlDiscordCleaner *cleaner, float *samples, size_t length);
