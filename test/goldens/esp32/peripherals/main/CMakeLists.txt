# Generated peripheral dependencies require ESP-IDF 5.4 or newer in the 5.x series.
if(NOT IDF_VERSION_MAJOR EQUAL 5 OR IDF_VERSION_MINOR LESS 4)
    message(FATAL_ERROR "Flint ESP32 firmware requires ESP-IDF 5.4/5.5 (5.x >= 5.4)")
endif()
idf_component_register(
    SRCS "main.c"
    INCLUDE_DIRS "."
    PRIV_REQUIRES esp_driver_gpio esp_driver_ledc esp_driver_uart esp_common log freertos
)
