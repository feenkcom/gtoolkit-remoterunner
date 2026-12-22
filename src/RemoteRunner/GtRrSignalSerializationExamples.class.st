Class {
	#name : #GtRrSignalSerializationExamples,
	#superclass : #Object,
	#category : #'RemoteRunner-Examples'
}

{ #category : #private }
GtRrSignalSerializationExamples >> assertErrorSignal: readSignal readBackFrom: aSignal [
	"Assert that the signal read back from a JSON log carries the description of the exception and that its message was not parsed as pipe-separated fields"
	self assertSignal: readSignal readFromOneLineMessageOf: aSignal.
	self assert: aSignal exceptionDescription notNil.
	self assert: readSignal exceptionDescription
		equals: aSignal exceptionDescription
]

{ #category : #private }
GtRrSignalSerializationExamples >> assertSignal: readSignal readFromOneLineMessageOf: aSignal [
	"Assert that the signal read back from a JSON log is of the class of aSignal, from the same process, and that its message was not parsed as pipe-separated fields"
	| message |
	message := String
				streamContents: [:stream | aSignal printOneLineContentsOn: stream].
	self assert: (message includesSubstring: ' | ') not.
	self assert: readSignal class equals: aSignal class.
	self assert: readSignal processId equals: aSignal processId asString.
	self assert: (readSignal properties at: #message) equals: message.
	self
		assert: (readSignal properties includesKey: #messageProcessingError) not
]

{ #category : #examples }
GtRrSignalSerializationExamples >> errorSignalsWithPipesInDescriptionReadFromJsonLog [
	"An error description containing ' | ' makes the reader parse the one-line message as pipe-separated fields, which sets a wrong processId: the error signals restore it, and their description, from their JSON keys"

	<gtExample>
	<return: #Array>
	| workerSignal mutexSignal readWorkerSignal readMutexSignal |
	workerSignal := GtRrWorkerStartErrorSignal new
			exception: (Error new messageText: 'first | second | third');
			yourself.
	mutexSignal := GtRrMutexWatchdogErrorSignal new
			monitorName: 'GtRemoteRunner sharedAccess';
			errorDescription: 'first | second | third';
			errorStack: 'GtRrTrackedMutex>>snapshot';
			yourself.
	readWorkerSignal := self signalReadFromJsonLog: workerSignal.
	readMutexSignal := self signalReadFromJsonLog: mutexSignal.
	self assert: (readWorkerSignal properties includesKey: #message) not.
	self assert: (readMutexSignal properties includesKey: #message) not.
	self assert: readWorkerSignal class equals: GtRrWorkerStartErrorSignal.
	self assert: readWorkerSignal processId equals: workerSignal processId asString.
	self
		assert: readWorkerSignal exceptionDescription
		equals: 'Error: first | second | third'.
	self assert: readMutexSignal class equals: GtRrMutexWatchdogErrorSignal.
	self assert: readMutexSignal processId equals: mutexSignal processId asString.
	self assert: readMutexSignal monitorName equals: 'GtRemoteRunner sharedAccess'.
	self assert: readMutexSignal errorDescription equals: 'first | second | third'.
	^ {readWorkerSignal.
		readMutexSignal}
]

{ #category : #examples }
GtRrSignalSerializationExamples >> gtRrResultProcessingErrorAnnouncement [
	<gtExample>
	| signal serialized deserialized reader errorInfo signals |

	errorInfo := { 'a' -> 1. } asDictionary.
	signal := GtRrResultProcessingErrorAnnouncement new
		workerAttributes: Dictionary new;
		workerId: 'a-b-c-d';
		errorInfo: errorInfo;
		remoteAddressString: '1.2.3.4';
		workingDirectory: '/a/d';
		yourself.
	serialized := String streamContents: [ :stream |
		signal printOneLineOn: stream ].
	reader := GtBeaconJsonLogReader new.
	signals := OrderedCollection new.
	deserialized := reader processLine: serialized into: signals.
	self assert: deserialized class equals: GtRrResultProcessingErrorAnnouncement.
	self assert: deserialized workerId equals: 'a-b-c-d'.
	self assert: deserialized errorInfo equals: errorInfo.
	self assert: deserialized remoteAddressString equals: '1.2.3.4'.
	self assert: deserialized workingDirectory equals: '/a/d'.
]

{ #category : #examples }
GtRrSignalSerializationExamples >> gtRrStampErrorSignal [
	<gtExample>
	| frame stampError signal dictionary deserialized |

	frame := StampErrorFrame new
		message: 'stamp error message';
		body: 'stamp error body';
		yourself.
	frame headers
		at: #contentType put: 'text/plain';
		at: #custom put: 'value'.
	stampError := StampError new
		errorFrame: frame;
		yourself.
	signal := GtRrStampErrorSignal fromStampError: stampError.
	dictionary := signal asGtJsonLogDictionary.
	deserialized := GtRrStampErrorSignal fromGtJsonDictionary: dictionary.
	self assert: deserialized class equals: GtRrStampErrorSignal.
	self assert: deserialized message equals: 'stamp error message'.
	self assert: deserialized headers equals: frame headers.
	self assert: deserialized body equals: 'stamp error body'.
	^ deserialized
]

{ #category : #examples }
GtRrSignalSerializationExamples >> jobShutdownSignalReadFromJsonLog [
	"A job shutdown signal written to a Beacon JSON log is read back as an end signal"

	<gtExample>
	<return: #GtRrJobShutdownSignal>
	| signal signals |
	signal := GtRrJobShutdownSignal new
			jobId: 'example-job';
			markAsEndSignal;
			yourself.
	signals := OrderedCollection new.
	GtBeaconJsonLogReader new
		processJsonLine: (GtBeaconJsonSignalSerializer new serializeSignal: signal logger: nil)
		into: signals.
	self assert: signals size equals: 1.
	self assert: signals first isEndSignalType.
	self assert: signals first isStartSignalType not.
	^ signals first
]

{ #category : #examples }
GtRrSignalSerializationExamples >> jobStartupSignalReadFromJsonLog [
	"A job startup signal written to a Beacon JSON log is read back as a start signal"

	<gtExample>
	<return: #GtRrJobStartupSignal>
	| signal signals |
	signal := GtRrJobStartupSignal new
			jobId: 'example-job';
			markAsStartSignal;
			yourself.
	signals := OrderedCollection new.
	GtBeaconJsonLogReader new
		processJsonLine: (GtBeaconJsonSignalSerializer new serializeSignal: signal logger: nil)
		into: signals.
	self assert: signals size equals: 1.
	self assert: signals first class equals: GtRrJobStartupSignal.
	self assert: signals first isStartSignalType.
	self assert: signals first isEndSignalType not.
	self assert: signals first jobId equals: 'example-job'.
	^ signals first
]

{ #category : #examples }
GtRrSignalSerializationExamples >> mqQueueDeletionFailedSignalReadFromJsonLog [
	"A queue deletion failure written to a Beacon JSON log is read back with the queue prefix and the description of the network error"

	<gtExample>
	<return: #GtRrMqQueueDeletionFailedSignal>
	| signal readSignal |
	signal := GtRrMqQueueDeletionFailedSignal new
			queuePrefix: 'gtrr-example';
			exception: (Error new messageText: 'connection refused');
			yourself.
	readSignal := self signalReadFromJsonLog: signal.
	self assertErrorSignal: readSignal readBackFrom: signal.
	self assert: readSignal queuePrefix equals: 'gtrr-example'.
	self
		assert: readSignal exceptionDescription
		equals: 'Error: connection refused'.
	^ readSignal
]

{ #category : #examples }
GtRrSignalSerializationExamples >> mutexWatchdogErrorSignalReadFromJsonLog [
	"A mutex watchdog error signal written to a Beacon JSON log is read back with the monitor name, the error description and the stack of the error"
	<gtExample>
	<return: #GtRrMutexWatchdogErrorSignal>
	| errorStack signal readSignal |
	errorStack := String cr
				join: #('GtRrTrackedMutex>>snapshot' 'GtRrMutexWatchdog>>check').
	signal := (GtRrMutexWatchdogErrorSignal new)
				monitorName: 'GtRemoteRunner sharedAccess';
				errorDescription: 'Instances of SmallInteger are not indexable';
				errorStack: errorStack;
				yourself.
	readSignal := self signalReadFromJsonLog: signal.
	self assertSignal: readSignal readFromOneLineMessageOf: signal.
	self assert: readSignal monitorName equals: 'GtRemoteRunner sharedAccess'.
	self assert: readSignal errorDescription
		equals: 'Instances of SmallInteger are not indexable'.
	self assert: readSignal errorStack lines size equals: 2.
	self assert: readSignal errorStack lines equals: errorStack lines.
	^readSignal
]

{ #category : #private }
GtRrSignalSerializationExamples >> signalReadFromJsonLog: aSignal [
	"Write the signal to a Beacon JSON log line and answer the single signal read back from it"
	| signals |
	signals := OrderedCollection new.
	GtBeaconJsonLogReader new
		processJsonLine: (GtBeaconJsonSignalSerializer new serializeSignal: aSignal
				logger: nil)
		into: signals.
	self assert: signals size equals: 1.
	^signals first
]

{ #category : #examples }
GtRrSignalSerializationExamples >> workerManagerErrorSignalReadFromJsonLog [
	"A worker manager error signal written to a Beacon JSON log is read back with the description of its exception"
	<gtExample>
	<return: #GtRrWorkerManagerErrorSignal>
	| signal readSignal |
	signal := (GtRrWorkerManagerErrorSignal new)
				exception: ([1 / 0] on: ZeroDivide do: [:ex | ex]);
				yourself.
	readSignal := self signalReadFromJsonLog: signal.
	self assertErrorSignal: readSignal readBackFrom: signal.
	self assert: readSignal exceptionDescription equals: 'ZeroDivide'.
	^readSignal
]

{ #category : #examples }
GtRrSignalSerializationExamples >> workerStartErrorSignalReadFromJsonLog [
	"A subclass of the worker manager error signal is read back from a Beacon JSON log as an instance of the subclass"

	<gtExample>
	<return: #GtRrWorkerStartErrorSignal>
	| signal readSignal |
	signal := GtRrWorkerStartErrorSignal new
			exception: (Error new messageText: 'boom');
			yourself.
	readSignal := self signalReadFromJsonLog: signal.
	self assertErrorSignal: readSignal readBackFrom: signal.
	self assert: readSignal exceptionDescription equals: 'Error: boom'.
	^ readSignal
]
