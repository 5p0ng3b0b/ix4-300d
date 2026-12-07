/*
 * ix4-fancontrol.c - Lightweight PWM fan daemon for Lenovo/Iomega ix4-300d
 * Polls ADT7473 thermal/tachometer sensors and SATA drivetemp hwmon nodes,
 * linearly scaling pwm1 between s_min and s_max from t_min to t_max.
 * Restores hardware automatic thermal cruise (pwm1_enable=2) on exit.
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define HWMON_DIR "/sys/class/hwmon"
#define DEFAULT_CONF "/etc/ix4-fancontrol.conf"

struct fan_config {
    char mode;
    double t_min;
    double t_max;
    int s_min;
    int s_max;
    int interval;
};

static volatile sig_atomic_t g_running = 1;
static volatile sig_atomic_t g_reload = 0;

static void handle_signal(int sig) {
    if (sig == SIGHUP) {
        g_reload = 1;
    } else {
        g_running = 0;
    }
}

static bool read_line_trim(const char *path, char *buf, size_t len) {
    FILE *fp = fopen(path, "r");
    if (!fp) {
        return false;
    }
    if (!fgets(buf, (int)len, fp)) {
        fclose(fp);
        return false;
    }
    fclose(fp);
    size_t n = strlen(buf);
    while (n > 0 && (*(buf + n - 1) == '\n' || *(buf + n - 1) == '\r' || *(buf + n - 1) == ' ')) {
        *(buf + n - 1) = '\0';
        n--;
    }
    return true;
}

static bool write_int_file(const char *path, int val) {
    FILE *fp = fopen(path, "w");
    if (!fp) {
        return false;
    }
    int rc = fprintf(fp, "%d\n", val);
    int err = fclose(fp);
    return (rc > 0 && err == 0);
}

static char *trim_ws(char *s) {
    while (*s && isspace((unsigned char)*s)) {
        s++;
    }
    size_t n = strlen(s);
    while (n > 0 && isspace((unsigned char)*(s + n - 1))) {
        *(s + n - 1) = '\0';
        n--;
    }
    return s;
}

/* Parse /etc/ix4-fancontrol.conf (mode N/F/Q, t_min, s_min, s_max, interval) */
static void load_config(const char *conf_path, struct fan_config *cfg) {
    cfg->mode = 'N';
    cfg->t_min = 20.0;
    cfg->t_max = 60.0;
    cfg->s_min = 60;
    cfg->s_max = 180;
    cfg->interval = 4;

    FILE *fp = fopen(conf_path, "r");
    if (!fp) {
        return;
    }

    char *line = calloc(1, 256);
    while (line && fgets(line, 256, fp)) {
        char *p = trim_ws(line);
        if (*p == '\0' || *p == '#') {
            continue;
        }
        char *eq = strchr(p, '=');
        if (!eq) {
            continue;
        }
        *eq = '\0';
        char *key = trim_ws(p);
        char *val = trim_ws(eq + 1);

        if (strcmp(key, "mode") == 0 && *val != '\0') {
            char c = (char)toupper((unsigned char)*val);
            if (c == 'F' || c == 'Q' || c == 'N') {
                cfg->mode = c;
            }
        } else if (strcmp(key, "t_min") == 0) {
            cfg->t_min = strtod(val, NULL);
        } else if (strcmp(key, "s_min") == 0) {
            int v = (int)strtol(val, NULL, 10);
            if (v >= 0 && v <= 255) {
                cfg->s_min = v;
            }
        } else if (strcmp(key, "s_max") == 0) {
            int v = (int)strtol(val, NULL, 10);
            if (v >= 0 && v <= 255) {
                cfg->s_max = v;
            }
        } else if (strcmp(key, "interval") == 0) {
            int v = (int)strtol(val, NULL, 10);
            if (v >= 1 && v <= 60) {
                cfg->interval = v;
            }
        }
    }
    free(line);
    fclose(fp);

    if (cfg->mode == 'F') {
        cfg->t_max = 55.0;
    } else if (cfg->mode == 'Q') {
        cfg->t_max = 65.0;
    } else {
        cfg->t_max = 60.0;
    }
}

/* Locate /sys/class/hwmon/hwmonN directory for the ADT7473 controller */
static bool find_adt7473(char *out_dir, size_t out_len) {
    DIR *d = opendir(HWMON_DIR);
    if (!d) {
        return false;
    }
    struct dirent *ent;
    char *path_buf = calloc(1, 512);
    char *name_buf = calloc(1, 128);
    bool found = false;

    while (path_buf && name_buf && (ent = readdir(d)) != NULL) {
        if (strncmp(ent->d_name, "hwmon", 5) != 0) {
            continue;
        }
        snprintf(path_buf, 512, "%s/%s/name", HWMON_DIR, ent->d_name);
        if (read_line_trim(path_buf, name_buf, 128) && strcmp(name_buf, "adt7473") == 0) {
            snprintf(out_dir, out_len, "%s/%s", HWMON_DIR, ent->d_name);
            found = true;
            break;
        }
    }
    free(path_buf);
    free(name_buf);
    closedir(d);
    return found;
}

/* Return highest temperature (C) across ADT7473 and SATA drivetemp sensors */
static bool read_max_temp(const char *adt_dir, double *out_max_c) {
    DIR *d = opendir(HWMON_DIR);
    if (!d) {
        return false;
    }
    struct dirent *ent;
    char *p_buf = calloc(1, 512);
    char *v_buf = calloc(1, 128);
    bool has_drive = false;
    double max_c = -273.15;

    while (p_buf && v_buf && (ent = readdir(d)) != NULL) {
        if (strncmp(ent->d_name, "hwmon", 5) != 0) {
            continue;
        }
        snprintf(p_buf, 512, "%s/%s/name", HWMON_DIR, ent->d_name);
        if (read_line_trim(p_buf, v_buf, 128) && strcmp(v_buf, "drivetemp") == 0) {
            snprintf(p_buf, 512, "%s/%s/temp1_input", HWMON_DIR, ent->d_name);
            if (read_line_trim(p_buf, v_buf, 128)) {
                char *endp = NULL;
                long milli = strtol(v_buf, &endp, 10);
                if (endp != v_buf) {
                    double c = (double)milli / 1000.0;
                    if (!has_drive || c > max_c) {
                        max_c = c;
                        has_drive = true;
                    }
                }
            }
        }
    }
    closedir(d);

    if (has_drive) {
        free(p_buf);
        free(v_buf);
        *out_max_c = max_c;
        return true;
    }

    snprintf(p_buf, 512, "%s/temp1_input", adt_dir);
    bool ok = false;
    if (read_line_trim(p_buf, v_buf, 128)) {
        char *endp = NULL;
        long milli = strtol(v_buf, &endp, 10);
        if (endp != v_buf) {
            *out_max_c = (double)milli / 1000.0;
            ok = true;
        }
    }
    free(p_buf);
    free(v_buf);
    return ok;
}

/* Main control loop: set manual PWM1, scale fan speed, restore auto on exit */
int main(int argc, char **argv) {
    bool debug = false;
    const char *conf_path = DEFAULT_CONF;

    for (int i = 1; i < argc; i++) {
        if (strcmp(*(argv + i), "-d") == 0 || strcmp(*(argv + i), "--debug") == 0) {
            debug = true;
        } else if ((strcmp(*(argv + i), "-c") == 0 || strcmp(*(argv + i), "--config") == 0) && (i + 1) < argc) {
            conf_path = *(argv + i + 1);
            i++;
        }
    }

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = handle_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGHUP, &sa, NULL);

    char *adt_dir = calloc(1, 512);
    char *pwm_path = calloc(1, 300);
    char *enable_path = calloc(1, 300);
    char *fan_path = calloc(1, 300);
    char *rpm_buf = calloc(1, 64);

    if (!adt_dir || !find_adt7473(adt_dir, 512)) {
        fprintf(stderr, "adt7473 hwmon not found\n");
        return 1;
    }

    snprintf(pwm_path, 300, "%s/pwm1", adt_dir);
    snprintf(enable_path, 300, "%s/pwm1_enable", adt_dir);
    snprintf(fan_path, 300, "%s/fan1_input", adt_dir);

    struct fan_config cfg;
    load_config(conf_path, &cfg);

    if (!write_int_file(enable_path, 1)) {
        fprintf(stderr, "Failed to set manual PWM mode on %s\n", enable_path);
        return 1;
    }


    while (g_running) {
        if (g_reload) {
            g_reload = 0;
            load_config(conf_path, &cfg);
                    if (debug) {
                printf("Reloaded %s (mode=%c t_max=%.1fC)\n", conf_path, cfg.mode, cfg.t_max);
                fflush(stdout);
            }
        }

        double max_temp = 0.0;
        if (read_max_temp(adt_dir, &max_temp)) {
            double spd;
            if (max_temp <= cfg.t_min) {
                spd = (double)cfg.s_min;
            } else if (max_temp >= cfg.t_max) {
                spd = (double)cfg.s_max;
            } else {
                spd = (double)cfg.s_min + (double)(cfg.s_max - cfg.s_min) * (max_temp - cfg.t_min) / (cfg.t_max - cfg.t_min);
            }

            int pwm_val = (int)(spd + 0.5);
            write_int_file(pwm_path, pwm_val);

            if (debug) {
                if (!read_line_trim(fan_path, rpm_buf, 64)) {
                    snprintf(rpm_buf, 64, "err");
                }
                printf("max=%.1fC mode=%c pwm=%d rpm=%s\n", max_temp, cfg.mode, pwm_val, rpm_buf);
                fflush(stdout);
            }
        }

        struct timespec req;
        req.tv_sec = cfg.interval;
        req.tv_nsec = 0;
        nanosleep(&req, NULL);
    }

    char auto_chan_path[PATH_MAX];
    snprintf(auto_chan_path, sizeof(auto_chan_path), "%s_auto_channels_temp", pwm_path);
    write_int_file(auto_chan_path, 1);
    write_int_file(enable_path, 2);
    return 0;
}
