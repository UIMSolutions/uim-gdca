sap.ui.define(["./ListController", "sap/m/MessageBox", "../model/api"], (ListController, MessageBox, api) => {
    "use strict";

    return ListController.extend("uim.gdc.cloudstorage.controller.Bucket", {
        routeName: "bucket",
        filterPaths: ["name", "contentType"],

        async loadData({ bucketId }) {
            const [items, buckets] = await Promise.all([
                api.get(`${api.path("buckets", bucketId)}/objects`),
                // Reading objects does not imply reading buckets.
                this.getSession().getProperty("/can/bucketRead") ? api.get("buckets") : []
            ]);
            return { bucketId, items, bucket: buckets.find(({ id }) => id === bucketId) || {} };
        },

        _objects() {
            return `${api.path("buckets", this.getView().getModel().getProperty("/bucketId"))}/objects`;
        },

        onBack() {
            this.getRouter().navTo("buckets");
        },

        onUpload() {
            this.openDialog("UploadDialog", { objectName: "", contentType: "text/plain", payload: "" });
        },

        /** The API carries payloads as JSON strings, so only UTF-8 text can be uploaded. */
        async onFileChosen(event) {
            const file = event.getParameter("files")?.[0];
            if (!file) {
                return;
            }
            const model = this._dialog.getModel("dialog");
            try {
                const payload = new TextDecoder("utf-8", { fatal: true }).decode(await file.arrayBuffer());
                model.setData({ objectName: file.name, contentType: file.type || "text/plain", payload });
            } catch {
                MessageBox.error(this.text("textFilesOnly"));
            }
        },

        async onSave() {
            if (await this.saveDialog(() => api.post(this._objects(), this.getDialogData()), "saved")) {
                this.refresh();
            }
        },

        onShow(event) {
            const { id } = this.rowOf(event);
            this.run(async () => {
                await this.openDialog("ObjectDialog", await api.get(`${this._objects()}/${api.path(id)}`));
            });
        },

        onDownload() {
            const { name, payload } = this.getDialogData();
            const link = document.createElement("a");
            link.href = URL.createObjectURL(new Blob([payload], { type: "application/octet-stream" }));
            link.download = name.split("/").pop();
            link.click();
            setTimeout(() => URL.revokeObjectURL(link.href), 1000);
        },

        async onDelete(event) {
            const { id, name } = this.rowOf(event);
            if (await this.confirmDelete(name)
                && await this.run(() => api.remove(`${this._objects()}/${api.path(id)}`), "deleted")) {
                this.refresh();
            }
        }
    });
});
