sap.ui.define([
    "sap/ui/core/format/DateFormat",
    "sap/ui/core/format/FileSizeFormat"
], (DateFormat, FileSizeFormat) => {
    "use strict";

    const icons = {
        bucket: "sap-icon://folder",
        object: "sap-icon://document",
        user: "sap-icon://person-placeholder",
        role: "sap-icon://role",
        tenant: "sap-icon://building"
    };

    return {
        dateTime(value) {
            return value ? DateFormat.getDateTimeInstance({ style: "medium" }).format(new Date(value)) : "–";
        },

        fileSize(value) {
            return FileSizeFormat.getInstance({ maxFractionDigits: 1 }).format(value ?? 0);
        },

        typeIcon(type) {
            return icons[type];
        }
    };
});
