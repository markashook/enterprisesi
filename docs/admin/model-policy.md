# Managed WSLC model policy

Deliver approved model files through the organization's offline software-distribution process. Place a model store compatible with the configured runtime in the configured ProgramData Models directory, normally C:\ProgramData\EnterpriseSI\Models. The manager mounts that directory into the model runtime container.

Define the aliases and the corresponding model names in config/approved-models.example.json in the package content, then install or repair to render the API gateway configuration. Verify each alias with an authenticated chat using the delivered model files.

The managed package requires RuntimeModelPullsEnabled to be false. The manager loads local container image tars, starts containers with image pulls disabled, and attaches them to its internal WSLC network.
