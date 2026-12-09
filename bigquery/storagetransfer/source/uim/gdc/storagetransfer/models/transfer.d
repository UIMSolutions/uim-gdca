module uim.gdc.storagetransfer.models.transfer;

struct StorageTransferJob {
    string id;
    string sourceUri;
    string destinationUri;
    bool overwrite;
    string status;
    string createdAt;
    string updatedAt;
}

struct TransferStats {
    ulong totalTransfers;
    ulong successfulTransfers;
    ulong cancelledTransfers;
}
