import Foundation

public final class BackgroundDownloadManager: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    public typealias ProgressHandler = @Sendable (UUID, Int64, Int64) -> Void
    public typealias CompletionHandler = @Sendable (UUID, Result<URL, Error>) -> Void
    public typealias ResumeDataHandler = @Sendable (UUID, Data?) -> Void

    private struct Job {
        var id: UUID
        var destination: URL
    }

    private let lock = NSLock()
    private var jobsByTaskID: [Int: Job] = [:]
    private var taskIDByJobID: [UUID: Int] = [:]
    private var tasksByJobID: [UUID: URLSessionDownloadTask] = [:]
    private let identifier: String
    private var sessionStorage: URLSession?

    public var onProgress: ProgressHandler?
    public var onCompletion: CompletionHandler?
    public var onResumeData: ResumeDataHandler?

    public init(identifier: String) {
        self.identifier = identifier
        super.init()
    }

    private var session: URLSession {
        lock.lock()
        defer { lock.unlock() }
        if let sessionStorage { return sessionStorage }
        let configuration = URLSessionConfiguration.background(withIdentifier: identifier)
        configuration.waitsForConnectivity = true
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        let created = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        sessionStorage = created
        return created
    }

    public func start(id: UUID, url: URL, destination: URL, resumeData: Data? = nil) {
        let task = resumeData.map(session.downloadTask(withResumeData:))
            ?? session.downloadTask(with: url)
        lock.lock()
        jobsByTaskID[task.taskIdentifier] = Job(id: id, destination: destination)
        taskIDByJobID[id] = task.taskIdentifier
        tasksByJobID[id] = task
        lock.unlock()
        task.resume()
    }

    public func pause(id: UUID) {
        guard let task = task(for: id) as? URLSessionDownloadTask else { return }
        task.cancel { [weak self] data in
            self?.onResumeData?(id, data)
        }
    }

    public func cancel(id: UUID) {
        task(for: id)?.cancel()
        removeJob(id: id)
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let job = job(taskID: downloadTask.taskIdentifier) else { return }
        onProgress?(job.id, totalBytesWritten, totalBytesExpectedToWrite)
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let job = job(taskID: downloadTask.taskIdentifier) else { return }
        do {
            try FileManager.default.createDirectory(
                at: job.destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: job.destination.path) {
                try FileManager.default.removeItem(at: job.destination)
            }
            try FileManager.default.moveItem(at: location, to: job.destination)
            onCompletion?(job.id, .success(job.destination))
        } catch {
            onCompletion?(job.id, .failure(error))
        }
        removeJob(id: job.id)
    }

    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error, let job = job(taskID: task.taskIdentifier) else { return }
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled,
           nsError.userInfo[NSURLSessionDownloadTaskResumeData] != nil {
            return
        }
        onCompletion?(job.id, .failure(error))
        removeJob(id: job.id)
    }

    private func task(for id: UUID) -> URLSessionTask? {
        lock.lock()
        let task = tasksByJobID[id]
        lock.unlock()
        return task
    }

    private func job(taskID: Int) -> Job? {
        lock.lock()
        defer { lock.unlock() }
        return jobsByTaskID[taskID]
    }

    private func removeJob(id: UUID) {
        lock.lock()
        if let taskID = taskIDByJobID.removeValue(forKey: id) {
            jobsByTaskID.removeValue(forKey: taskID)
        }
        tasksByJobID.removeValue(forKey: id)
        lock.unlock()
    }
}
