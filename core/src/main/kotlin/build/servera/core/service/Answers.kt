package build.servera.core.service

import build.servera.core.APIClient
import build.servera.core.Deployment
import kotlinx.serialization.Serializable
import java.util.UUID

/** A deployment as its own address answers: its containers stand beside it. */
@Serializable internal class DeploymentAnswer(val deployment: Deployment)

suspend fun APIClient.deployment(id: UUID): Deployment = get<DeploymentAnswer>("/deployments/$id").deployment

/** A line a function printed, for its test and its requests. */
@Serializable data class PrintedLine(val id: Long, val message: String = "", val level: String? = null, val replica: String = "")

/** `newest`: where to read on from. */
@Serializable class PrintedPage(val entries: List<PrintedLine> = emptyList(), val newest: String? = null, val hasMore: Boolean? = null)
