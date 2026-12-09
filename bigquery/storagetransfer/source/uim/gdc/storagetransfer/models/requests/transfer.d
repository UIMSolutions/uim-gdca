module uim.gdc.storagetransfer.models.requests.transfer;

struct CreateTransferRequest {
    string sourceUri;
    string destinationUri;
    bool overwrite = false;
}
